# Spec: `@std.async`

Status: **done** (2026-10-07), except channels between threads (not in
this version, decision 26). Designed with the user (2026-10-07; the
session is ASYNC_EXAMPLES.md, not committed). Round 4's base: `@std.net`, `@std.tls`
and `@std.http` are built on it.

## Objective

Concurrency with the stability of Go and without function colors: tasks
are coroutines that wait for sockets, timers, processes, channels and
signals while the others run, with code that reads top to bottom. Every
task belongs to a group (structured concurrency, as Trio), cancellation
and timeouts are scopes (no `ctx` to pass around), and nothing is lost
silently.

## The model

- **No colors.** A function that waits (`time.sleep`, a socket read,
  `child:wait()`, `channel:receive()`) has the same signature in a task and
  out of one. In a task it yields to the scheduler; elsewhere it runs the
  event loop until its own wait is over, so the other tasks advance
  meanwhile. No `@std` API is duplicated, and a program without tasks
  behaves as before.
- **The loop is implicit** (as Go): the program's main code is the first
  "task"; there is no `async.run`. When the main chunk ends, the tasks
  still alive are handled by `async.on_exit` (by default: cancelled, with a
  warning naming them).
- **Yields pass through `pcall`, `xpcall` and user coroutines.** Lua 5.1
  cannot yield across `pcall` (a C call). luna's runtime installs a
  `pcall`, an `xpcall` and a `coroutine.resume`/`wrap` that pass the
  scheduler's yields (marked with a private value) outward, to the
  scheduler or to the main thread, which runs the loop for them. Outside
  coroutines they are the native functions.

## API

```lua
local async = require("@std.async")

local task = async.spawn(fn, ...)            -- {name = "...", group = g}
task:wait()  task:cancel(reason)  task:done()

local results = async.group(function(g)       -- waits for its tasks; one fails: the others are cancelled
    g:limit(10)
    g:spawn(fn, ...)
end)
async.all(f1, f2, ...)   async.race(f1, f2, ...)   async.settle(f1, f2, ...)

async.sleep(seconds)                          -- also time.sleep in a task
async.timeout(seconds, fn)                    -- nil, "async.timeout: ...", "timeout"
async.deadline(t, fn)  async.scope()  async.shield(fn)

local ch = async.channel(capacity)            -- send, receive, close, items, try_send, try_receive
async.select({{ch, "receive"}, {other, "send", value}, {timeout = 1}})
async.semaphore(n)  async.event()  async.mutex()

async.thread(fn, ...)  async.threads({size = n})   -- Lua states of their own, values copied
async.signal("TERM")                          -- waits for a signal
async.readable(fd, timeout)  async.writable(fd, timeout)   -- for @std.net and friends
async.tasks()  async.on_exit(policy)
```

## Behavior

- Cancellation reaches a task at its next wait as the error
  `{code = "cancelled"}`; code between waits is never interrupted.
  `async.shield` protects a section (clean-up).
- A group waits for all its tasks; the first error cancels the others and
  is raised by the group after they end. `settle` collects every outcome.
- Timeouts and deadlines nest: the nearest one wins, and children inherit
  it.
- Errors of a task that nobody waits for are reported on stderr when it
  ends (never lost).
- SIGQUIT (Ctrl-\) dumps the tasks with what they wait for and their
  tracebacks, as Go does.
- `async.on_exit({action = "cancel" | "wait" | "kill", grace, warn})` or
  a function of the live tasks decides what happens to them at the end.

## Technical design

- Native core (`@std.async.native`): an `epoll` poller for descriptors
  (no `poll` fallback: every supported kernel has epoll), a monotonic
  clock, an eventfd that signal handlers write to (decision 19), and the
  threads (`thread.c`). `@std.process` watches a child's end through a
  `pidfd`.
- The scheduler is Lua (`async.lua`): a ready queue, a timer heap, the
  waits per descriptor, groups and scopes.
- The runtime (`src/runtime/runtime.c`) installs the pass-through
  `pcall`/`xpcall`/`coroutine.resume`/`coroutine.wrap` in every program
  (`luna run` and binaries), calls `async`'s exit hook when the main
  chunk returns, and makes the states of threads.
- Integration: `time.sleep`, `@std.process` (child reads, writes and
  waits), `fs.watch` and tty's reads wait through `async` when it is
  loaded (decision 21). Blocking reads of regular files are not
  integrated: a task that reads a large file can do it in a thread.
- Threads: a pthread per Lua state, values copied in and out (decisions
  22–26); channels between states are not part of this version.

## Testing strategy

`tests/std/async_test.lua`: order of execution, sleeps measured on the
monotonic clock, groups and their errors, cancellation at waits, timeouts
nested, shields, channels (buffered, unbuffered, closing), select,
semaphores, events, mutexes, yields through pcall/xpcall and user
coroutines, the main thread pumping the loop, on_exit policies (child
programs), integration with sleep, processes, signals and fs.watch, and
threads. Runs as a binary on the three targets.

## Success criteria

1. A thousand tasks sleeping 10 ms each end in about 10 ms, not 10 s.
2. `pcall(function() async.sleep(0.01) end)` works in a task.
3. No task is ever lost silently: an error or a task alive at the end is
   reported.

## Decisions

1. The loop is implicit (the user's choice): the program is already a task.
2. Tasks alive at the end are cancelled with a warning by default, and
   `async.on_exit` makes it fully configurable (the user's choice).
3. Cancellation by scopes, as Trio (the user's choice).
4. Threads in the first version (the user's choice).
5. Names of our own (`group`, `all`, `race`, `settle`…), not Go's.
6. Yields pass through `pcall`/`xpcall`/coroutines by wrappers installed
   by the runtime, not by changing Lua 5.1 (vendored unchanged).
7. `async.spawn({name = "..."}, fn, ...)`: options come first, as a
   table, so `fn`'s own arguments stay a plain `...`.
8. `async.readable`/`writable` accept one waiting task per descriptor
   and direction: a second one is an error (the modules that do I/O own
   their descriptors).
9. A cancellation error carries the scope that raised it: `timeout`,
   `scope:run` and groups turn only their own into a result, and pass
   other scopes' cancellations up.
10. A wait cannot happen inside the iterator of a generic `for` or in a
    metamethod: Lua 5.1 calls them through a C boundary ("attempt to
    yield across metamethod/C-call boundary"). Iterators that wait are
    called by hand (`local x = next_item() while x do … end`); modules
    that do I/O offer read functions next to their iterators.
11. A group raises the failed task's error value unchanged (its
    traceback goes to the report only when nobody observes the task).
12. Channels carry any value but `nil`. `send` and `receive` follow the
    error convention: `nil, message, "closed"` on a closed channel (a send
    too, instead of Go's panic); `try_send`/`try_receive` add `"full"`
    and `"empty"`. Closing wakes every waiting sender and receiver.
13. `async.select` takes the first ready case in the order given (not at
    random, as Go): results are reproducible, and a caller that wants
    fairness rotates its cases. It returns the case's index and its
    result; a timeout case returns only its index.
14. A wait that cannot yield (decision 10) raises a clear error, found by
    the native `yieldable()` (Lua 5.1's call counters, through
    `lstate.h`), instead of Lua's "attempt to yield across
    metamethod/C-call boundary". `channel:items()` works in a `for` in
    the main code; in a task it is called by hand.
15. Waits in a queue (channels, semaphores, events, mutexes, a group's
    free places) leave it when they fire for any reason (a cancellation,
    another case of a select): a cancelled waiter never takes a value or
    a place from the next one.
16. Inside a coroutine, every yield of a protected call passes to the
    coroutine around it (Lua 5.2's behavior), not only the waits: a
    generator may yield inside `pcall`.
17. Inside a coroutine, `xpcall`'s handler runs after the protected
    function's coroutine has died (Lua 5.1 cannot run it at the error
    point and still yield). `debug.traceback` as the handler reads the
    dead coroutine's stack, so its traceback is where the error happened;
    another handler that takes a traceback itself sees the wrapper's.
    `async.dump()` has the same limit for a task waiting inside `pcall`:
    its traceback stops at the `pcall`.
18. A group raises its first failure; a later failure in the same group
    is reported on stderr, never dropped. A group that has ended refuses
    new tasks.
19. A signal handler of @std.signal runs at the next instruction of the
    main thread, possibly inside the scheduler: async's handlers only mark
    the signal and write to an eventfd that wakes the poller, and the loop
    delivers it between turns. `async.signal` wakes every task waiting for
    the signal; one that arrives with nobody waiting is kept for the next
    wait. From the first wait on, the signal no longer has its default
    action.
20. SIGQUIT prints `async.dump()` on stderr and the program goes on (the
    user's choice), installed when @std.async loads and only if SIGQUIT
    has its default action; a handler of the program's own wins.
21. Modules wait through async only when the program loaded it
    (`package.loaded["@std.async"]`), never requiring it: `time.sleep`,
    @std.process (its core does each wait in steps and answers the
    descriptors it would wait for), `fs.watch` and tty's reads.
22. `async.thread(fn, ...)` returns a task: wait, cancel, names, groups
    and error reports are the tasks'. Its state is made by luna's runtime
    as the program's is (registry["luna.new_state"]: same preload,
    package.path and root), so it requires the same modules in `luna run`
    and in binaries. `fn` travels as bytecode: a function that uses the
    locals around it (upvalues) is an error naming them.
23. Values cross by copy, in C, by the thread that owns both states at
    that moment (before the pthread starts, after it ends): nil, booleans,
    numbers, strings and tables of those, shared tables and cycles kept,
    metatables dropped; anything else is an error naming its type.
24. A thread's state has a count hook from its start (coroutines created
    there inherit it; hooks are per coroutine). Cancelling only raises an
    atomic flag; the hook then raises `registry["luna.cancel"]` within a
    thousand instructions, again and again, and the runtime's `pcall`,
    `xpcall` and `coroutine.resume` let that value through, so a `pcall`
    in the thread's loop cannot swallow it. Code inside a C call finishes
    first, and the task waits for the thread to end. A `debug.sethook` of
    the thread's own replaces the hook (its cancellation then waits). A
    thread's pthread has an 8 MiB stack (musl's default is 128 KiB) and
    starts with every signal blocked.
25. Signals are the program's: a thread's state (registry["luna.thread"])
    cannot install or dispatch handlers (@std.signal, async.signal), and
    @std.async does not install the SIGQUIT dump there.
26. `async.threads({size = n})` is a pool over a semaphore: each `run`
    starts a fresh state (globals never leak between jobs). Channels
    between threads are not part of this version.
27. What is safe in a thread (found by the review of T5): @std modules
    keep no state between calls except these. `@std.hash`'s tables are
    built once (`pthread_once`); `@std.process`'s registry of child groups
    takes a mutex. `@std.crypto` is built with TF-PSA-Crypto's threading
    (`MBEDTLS_THREADING_C`, pthread; the user's choice); `env.set`
    against `os.getenv` in another thread, and `os.date`, race in libc.
28. `async.spawn({detached = true}, fn)` starts a task outside the
    scopes of the code that starts it (added for @std.tls, found by its
    second security review): a server's accepting task and handshakes
    serve later `accept` calls, so a timeout around one call must not
    cancel them; the module stops them itself (`server:close()`).
29. Speed for servers (found with @std.http's benchmark): inside a
    coroutine, `pcall` reuses the coroutines it runs calls in (a pool of
    at most 32: one whose call returned waits for the next; one whose
    call failed is dropped), instead of creating one per call; a timer
    that is cancelled leaves the heap at once (each entry knows its
    place), so idle timeouts cancelled thousands of times a second do not
    pile up; a wait's description is made only when someone reads it (a
    dump, a deadlock).
