# Spec: `@std.sandbox`

Status: **implemented** (R1 to R5 of tasks/repl/todo.md, 2026-12-04). Roadmap: item 6.1 of `tasks/roadmap.md` (the REPL runs on it), and
6.3 (Symbiosis: a sandbox per bridge client, tasks/symbiosis.md).

## Objective

Lua running Lua: a program creates a separate Lua state, a *box*, runs code in it with limits, and
gets back the results as data. The box's globals, its `package.loaded` and its memory are its own.
Code in a box can never reach the program's values, and it can never take the program down: a box that
runs out of memory, loops forever or raises comes back as `nil, message, code`.

Who uses it:
- luna's REPL. A user's code runs in a box, the editor and luna's own code outside it, and Ctrl-C stops
  a runaway loop.
- The bridge (Symbiosis). Each engine client gets its own box.
- Programs that run code they do not trust: plugins, configuration written in Lua, a calculator, a
  game's mods.

## API

```lua
local sandbox = require("@std.sandbox")

local box = sandbox.new{
  std = {"json", "fmt"},     -- the @std modules code in the box may require (default: every one)
  path = false,              -- false: no modules from disk; true: the program's package.path (default false)
  memory = 64 * 1024 * 1024, -- bytes the box may hold (default: no limit)
  instructions = 1e8,        -- VM instructions per call (default: no limit)
  timeout = 2,               -- seconds per call (default: no limit)
  globals = {name = "luna"}, -- data copied into the box's globals
  os = false,                -- false: `os` and `io` are left out (default true when path or the std list allows files)
}

local sum = box:run("return 1 + 2")                 -- 3
local ok, message, code = box:run("while true do end")
-- nil, "sandbox: instruction limit (100000000) reached", "instructions"

local add = assert(box:load("return function(a, b) return a + b end")())
print(add(2, 3))                                    -- 5: the call runs inside the box

box:set("config", {debug = true})                   -- a global of the box, copied in
print(box:get("config").debug)                      -- true, copied out
print(box:memory())                                 -- bytes in use
box:close()
```

| Function | Does |
|---|---|
| `sandbox.new(opts)` | A new box. Raises for bad options (a programming error); `nil, message, "memory"` when the state cannot be made |
| `box:run(code, ...)` | Compiles `code` as a chunk (name `opts.name` or `"=sandbox"`) and calls it with `...`. Returns its results, copied out |
| `box:load(code, name?)` | Compiles `code` and returns it as a `std.sandbox.Function`. Each call of that object runs inside the box with the limits. A call that returns a function returns another `std.sandbox.Function` |
| `box:set(name, value)` / `box:get(name)` | A global of the box, copied in or out |
| `box:interrupt()` | Stops the running call at its next instruction with the code `"interrupted"`. Safe to call from a signal handler of @std.signal and from another task |
| `box:memory()` | Bytes the box's state holds |
| `box:pump(timeout?)` | Runs the box's tasks that are ready; with a timeout it also waits for the others, until none is alive or the time passes. Returns how many are alive |
| `box:wait_readable(fd, timeout?)` | Runs the box's tasks until `fd` can be read: `true`, or `nil, message, "timeout"` |
| `box:close()` | Frees the state. Later calls raise. Boxes are also closed when collected |

**Values crossing.** Values cross the boundary as @std.async's threads copy them, through the same C
code:
- nil, booleans, numbers, strings and int64 are copied;
- tables are copied deeply, keeping shared and cyclic references;
- functions of the box come out as `std.sandbox.Function` objects;
- anything else (a coroutine, a userdata, a function of the program going in) is
  `nil, "sandbox: cannot copy a <type>", "invalid"`.

**Errors (`nil, message, code`).**

| Code | When |
|---|---|
| `syntax` | The code does not compile |
| `runtime` | The code raised. The message is the error with its traceback inside the box |
| `memory` | The box went over `memory`. The box stays usable: what the failed call allocated is collectable |
| `instructions` | The box went over `instructions` |
| `timeout` | The call went over `timeout` |
| `interrupted` | `box:interrupt()` stopped the call |
| `invalid` | A value could not cross |
| `closed` | The box was closed (a `std.sandbox.Function` of a closed box answers it) |
| `busy` | A call was started while another of the same box was running (from a signal handler) |

A box's `error()` with a table value comes out as that table, copied, when it can cross. Otherwise it
comes out as its `tostring`.

## Inside a box

- **The base library.** A box has Lua's base functions, `string`, `table`, `math` and `coroutine`, and
  the runtime's wrappers (`pcall`, `xpcall` and `coroutine` that let @std.async's waits pass). `os` and
  `io` are there only when `os` is true. `debug` is never there, and neither is `loadstring` with a
  bytecode string: no `string.dump` round trip, and `load*` refuse a chunk that starts with `\27`.
- **`require`.** It finds `@std.<name>` and `std.<name>` for the modules in `std` (an @std module
  that needs another, such as `@std.http` needing `@std.net`, gets it; the box does not). Modules from
  disk are found only with `path = true`, on the program's `package.path`. Native C modules of a
  project are never loaded in a box: luna loads no shared object.
- **Async.** A box is a state made like an `async.thread`'s (`registry["luna.new_state"]`): @std.async
  works inside it. Its loop runs while a call of the box runs, including the main code's waits. Tasks
  left pending when a call returns resume at the box's next call. `box:pump(timeout)` runs the box's
  loop until nothing is ready or `timeout` passes, and `box:wait_readable(fd, timeout)` runs it until
  `fd` can be read. These two exist for the REPL, so that tasks started at the prompt keep running
  while the person types.
- **Limits.**
  - `instructions` and `timeout` are checked by a count hook every 1000 instructions. The time is the
    monotonic clock, counted while the box runs. Lua code cannot remove the hook: `debug` is absent.
    A C function that blocks (a socket read with no deadline) is reached only when it returns.
    @std's blocking calls wait through @std.async when it is loaded, so the hook runs again.
    The same holds for any single long C call (a catastrophic pattern): see decision 15.
  - `memory` is the state's allocator counting bytes. Past the limit an allocation fails and Lua raises
    "not enough memory". The `pcall` inside the box cannot keep that error: the box marks itself and
    the call ends with `memory` once the stack is back at the boundary.

## Project structure

```
src/std/sandbox/sandbox.lua    the API (Lua over the core), annotations, examples
src/std/sandbox/native.c       luaopen_std_sandbox_native: states, allocator, hook, copying, interrupt
src/std/async/copy.h           the value copying shared with async.thread (moved out of thread.c)
tests/std/sandbox_test.lua     every function, every error code, the limits, escapes
```

## Testing strategy

- Unit (`luna test`): run, load, set/get, interrupt, every error code, values that cannot cross,
  cycles, int64.
- Escapes: reach the program's globals through a metatable, `string`'s metatable, `debug`, bytecode,
  `getfenv(0)`, `package.loaded`, `require` of a core, a coroutine resumed outside the box. Each of
  these must fail.
- Limits: a box over memory leaves the program working and the box usable. A box under `pcall` hits
  the instruction limit. Interrupting from a signal handler and from a task. Each limit sits beside
  async waits.
- Built as a binary (`tests/std/binaries.sh`), as every @std test.

## Boundaries

- Always: the box never shares a table with the program, and every value is copied.
- Ask first: limits on file or network access by path or host (that is build.lua's permission model,
  a different thing); loading a project's C modules in a box.
- Never: `debug` in a box, bytecode into a box (from a string, a reader or a file), a shared object
  loaded, a Lua finalizer made by the box (decision 14).
- Known limit: a long C call is not interruptible (decision 15).

## Decisions

1. A separate `lua_State`, not `setfenv` on one state (2026-12-04). Only a separate state gives a
   memory limit, a hook that cannot be removed, and metatables of strings the box cannot change for the
   program. It costs about 50 KB and 0.3 ms per box.

2. **A closed box raises, its Functions answer `closed`** (2026-12-04). `box:run` and the other methods of a
   closed box are programming errors and raise; a `std.sandbox.Function` that outlives its box cannot know,
   so calling it returns `nil, message, "closed"`.
3. **A code `busy`** (2026-12-04) for a call started while the box runs one: the only code that runs during
   a call is a handler of @std.signal (the call blocks the program's thread), and it may not call the box
   except `box:interrupt()`.
4. **The person's code has globals of its own** (2026-12-04). `internal/boot.lua` builds a table `E` (the base
   functions, copies of `string`, `table`, `math` and `coroutine`, `require`, `package`, `load*`,
   `getfenv`, `setfenv`, `os` and `io` when allowed) and every chunk runs with it as its environment. The
   state's real globals stay for @std's modules, which need `debug`, `string.dump` and the real
   `require`. `string`'s metatable points to the copy without `dump`. `getfenv` never returns the real globals
   (it returns `E`) and `setfenv` refuses a function that is not the person's. `loadfile` and `dofile` do not
   exist; `os` has no `exit` and `execute`, `io` no `popen`. Bytecode is refused by `load`, `loadstring`,
   `run` and `load` (`syntax`).
5. **`os` and `io` default** (2026-12-04): present when `path` is true, when `std` is not given, or when it
   lists `fs`; absent otherwise. `os` can always be forced.
6. **How a limit stops a call** (2026-12-04). The hook (every 1000 instructions), the allocator and
   `box:interrupt()` set a reason and raise the registry's `luna.cancel` of the box, which luna's `pcall`,
   `xpcall` and `coroutine.resume` rethrow. The reason stays set, so every later tick raises again until the
   call ends (a C function that swallows the error cannot keep it). The allocator refuses growth past `memory`
   (the state's own bytes, about 130 KB at the start, count) and then allows 64 KiB more for error handling;
   a call during which it refused ends with `memory` even if Lua code caught the "not enough memory", and
   the state is collected afterwards.
7. **Waits inside a call** (2026-12-04). @std.async's `step` asks `registry["luna.yield"].bound` before
   it sleeps; the box sets it to a function that applies the limits and returns 0.05, the longest a wait
   may last. So a timeout, an instruction limit or an interrupt reaches a task that sleeps. Tasks the host
   stopped this way are not reported as failed tasks.
8. **Signal handlers during a call** (2026-12-04). The program's own hook cannot run while its thread sits in a
   call, so the box's hook looks at `registry["luna.signal_pending"]` and runs `@std.signal.native.dispatch`
   in the calling state; errors of the handlers are dropped. This is how `signal.on("INT", function()
   box:interrupt() end)` works. `interrupt` itself is an atomic flag, safe from any thread; it is cleared when
   a call starts, so it only stops a call that is running. From a task it is callable, but a call blocks
   the program's thread, so a task can only run it before or after a call.
9. **`pump` and `wait_readable`** (2026-12-04) run as calls whose time limit is not counted (waiting for a
   key must not time out), with the instruction and memory limits and `interrupt`. `pump(timeout)` runs the
   ready tasks and, for `timeout > 0`, waits for the others in slices of 20 ms until none is alive; it
   returns the number alive (0 if @std.async was never loaded in the box). Tasks left by a call otherwise
   resume at the box's next wait.
10. **Values** (2026-12-04): int64 crosses by value; a function of the box going out becomes a
    `std.sandbox.Function` (a userdata with `__call`, keeping its box alive; its number in a registry table
    of the box is released after it is collected, at the next call); a Function going back into its own box
    is the function again, into another box it is `invalid`. The copier is `src/std/async/copy.h`, extended
    by `LUNA_COPY_OTHER`.
11. **Modules in built programs** (2026-12-04): the build finds modules by the program's literal
    `require`s, so a module that a box requires from a string is in a binary only if the program requires
    it by name too. `@std.async` (needed by `pump`) and `@std.int64` are linked by `@std.sandbox` itself.
12. **`name`** (2026-12-04): an option for the chunk name of `run` (default `=sandbox`); `load` takes its own.
13. **Results and failures share the `nil, message, code` shape** (2026-12-04): a chunk that itself returns
    `nil, "x", "runtime"` cannot be told from a failure, as with every function of @std; use the code
    in the third value only after a first `nil`.
14. **Nothing of the box runs outside the limits** (2026-12-05, from two adversarial reviews). A Lua finalizer
    (`__gc`) runs with the debug hooks off (Lua 5.1's `GCTM` sets `allowhook = 0`), so one that loops can
    never be stopped, and it would run in a collection, in `box:close()` or in the host's own GC, outside any
    limit. The box therefore cannot make one: `newproxy` is not in it (a table's `__gc` is ignored by 5.1),
    `getmetatable` of a userdata answers nil, and the metatable of files is made private (its `__index` was
    itself, so `io.stdout.__index` was the metatable: `boot.lua` gives it a table of methods and
    `__metatable = false`). No @std userdata shares its metatable with its methods table. The same rule
    for the host side of a failure: an error value that cannot be copied is named by the type of what is in
    it (`an error value that cannot be copied (it holds a thread)`), never converted with `tostring` outside
    the call; a function, userdata or thread error is turned to text inside the call, by the handler.
15. **What the limits cannot reach** (2026-12-05). They are checked between VM instructions (and while a
    task waits through @std.async). One C function that runs long (a Lua pattern with catastrophic
    backtracking, a huge `string.rep`) is reached only when it returns, whatever the limits say; vendored
    Lua is not modified to count inside its C functions. A program that must stay in control keeps the
    box where it can end it from outside: the REPL's second Ctrl-C does (exit 130).
16. **`require` in a box** (2026-12-05): a module that is simply not there fails with Lua's own message
    (`module 'x' not found:`, `no field package.preload['x']`, the files tried with `path = true`), raised at
    the caller's level; the sandbox wording (`the sandbox does not allow it`) is only for what the `std`
    list or the rules refuse (an @std module not in the list, a core, an internal part, a name that is not
    `@std.` and letters, digits and underscores joined by dots). With `path = true` the box reads the file
    itself, refuses one that starts with `\27` and compiles the very text it read (nothing is checked and
    then loaded again), with the root-relative chunk name the runtime's loader gives.
17. **Limits as numbers** (2026-12-05): the messages print them with `%f` (Lua's `%.14g`, so `3000000000`
    and not a wrapped `int`); a memory limit over 2^62 (or infinite) is 2^62 and one under 1 byte is 1.
18. **`internal` lists internal parts only** (review fix, 2026-12-05): each name must be `<module>.internal.<part>`
    (`bridge.internal.server`); anything else raises, so the option cannot widen the `std` list. No option lets a
    box require a `luna.*` module: they are not in a box's `package.preload`, and `path = true` reads files
    of `package.path` only (tests/std/sandbox_test.lua).
