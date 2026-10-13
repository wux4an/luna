# Spec: `@std.process`

Status: **implemented**. Plan and tasks: `tasks/archive/std-system/`. Map: [`std-system.md`](std-system.md) (id
`std-process`, depends on `std-conventions`, `std-env`, `std-time`).

## Objective

Run other programs safely and simply: arguments as a list (never a shell
string), output captured without deadlocks, timeouts that also stop what
the program started, and long-running children you can talk to. Replaces
`os.execute`/`io.popen`, which go through `/bin/sh`.

Luna's rule "luna never executes another program" is about the compiler;
a user's program may run whatever it wants.

## API

```lua
local process = require("@std.process")

-- The common case: the output of a command, or an error
local branch = assert(process.output({"git", "branch", "--show-current"}))

-- Full control: every stream and the exit status
local r = assert(process.run({"make", "-j4"}, {cwd = "build", timeout = 600}))
if not r.ok then
    io.stderr:write(r.stderr)
end

-- A child you talk to
local child = assert(process.spawn({"sort"}, {stdin = "pipe", stdout = "pipe"}))
child:write("b\na\n")
child:close_stdin()
for line in child:lines() do print(line) end
assert(child:wait())
```

### Commands

A command is an array of strings: `{program, arg1, arg2, …}`. A program
with a `/` is a path; otherwise it is searched in `PATH` (the `PATH` of
`opts.env` if given, else the current one). Arguments reach the program
exactly as given: no shell, no quoting, no globbing.

| Function | Result |
|---|---|
| `process.run(cmd, opts?)` | A result (below) once the program ended, whatever its exit status; `nil, message, code` only if it could not run (`not_found`, `permission`, `invalid`) |
| `process.output(cmd, opts?)` | Its stdout as a string when it exits with 0; otherwise `nil, message, "exit"` (or `"timeout"`), the message ending with the first lines of stderr |
| `process.spawn(cmd, opts?)` | A running child (below), or `nil, message, code` |
| `process.exec(cmd, opts?)` | Replaces the current program (`execve`); returns only on failure (`nil, message, code`). Pending `io` output is flushed first. |
| `process.which(name)` | The absolute path `PATH` resolves `name` to, or `nil, message, "not_found"` |
| `process.kill(pid, signal?)` | `true`; `signal` a name (`"TERM"`, default) or number |

### Options

| Option | Values | Default |
|---|---|---|
| `cwd` | Directory to run in | current |
| `env` | A table merged over the current environment; `false` removes a variable | — |
| `clear_env` | `true`: start from an empty environment (plus `env`) | `false` |
| `stdin` | a string (fed to the program), `"inherit"`, `"null"`, `"pipe"` (`spawn` only) | `"null"` |
| `stdout` | `"capture"`, `"inherit"`, `"null"`, `"pipe"` (`spawn` only) | `"capture"` (`run`, `output`, `spawn`) |
| `stderr` | the same, plus `"stdout"` (merged into stdout) | `"capture"` |
| `timeout` | seconds; the program and everything it started are stopped | none |
| `grace` | seconds between `TERM` and `KILL` on timeout or `kill` | `1` |
| `detach` | `spawn` only: a new session; not stopped when the handle is collected | `false` |
| `group` | `spawn` only: its own process group, so `kill` reaches everything it started; Ctrl-C is still forwarded to it | `false` |

Unknown options and invalid values raise (programming errors).

### Result

```lua
{
    ok = true,          -- exited with status 0
    code = 0,           -- exit status, or nil when killed by a signal
    signal = nil,       -- "KILL", "TERM"… when killed by a signal
    timed_out = false,  -- stopped by `timeout`
    stdout = "…",       -- captured output ("" when not captured)
    stderr = "…",
    duration = 0.42,    -- seconds
    pid = 12345,
}
```

A non-zero exit is **not** an error of `run`: the program ran and the
result says how it went. `output` is the function that treats it as one.

### Child (`spawn`)

| Method / field | Result |
|---|---|
| `child.pid` | Process id |
| `child:write(data)` | `true` (stdin `"pipe"`); blocks until written |
| `child:close_stdin()` | `true`; the program sees end of file |
| `child:read(n?, timeout?)` | Up to `n` bytes (default: what is available, blocking for at least one, at most `timeout` seconds: then `nil, message, "timeout"`) from stdout `"pipe"`; `nil` at end of file |
| `child:lines()` | Iterator over stdout lines (without `\n`) |
| `child:wait(timeout?)` | The result (captured streams filled); with `timeout`, `nil, message, "timeout"` if still running (the child keeps running) |
| `child:kill(signal?)` | `true`; `"TERM"` by default |
| `child:running()` | Boolean |

A child's handle that is garbage collected (or still running when the
Lua state closes) is stopped and reaped, unless `detach = true`. No
zombie processes are left behind.

## Behavior

- **No deadlocks:** while a program runs, `run`/`output`/`wait` feed
  stdin and drain stdout and stderr together (`poll`), so large inputs and
  outputs in both directions never block each other.
- **Timeouts stop the whole tree:** a program with a `timeout` runs in its
  own process group; on timeout the group gets `TERM`, then `KILL` after
  `grace`. The result has `timed_out = true`.
- **Ctrl-C always works.** Without a `timeout` the program stays in Luna's
  process group, so the terminal's signals reach both. With one, while any
  such child is alive Luna handles `INT`, `TERM`, `HUP` and `QUIT` by
  forwarding the signal to every child group, restoring the default action
  and raising it on itself: Luna and the whole tree end as they would
  without the group. The handler is removed when the last child is gone.
  (`kill -9` of Luna cannot be forwarded; like any program, its children
  then outlive it.)
- Children never inherit Luna's other file descriptors (`O_CLOEXEC`
  everywhere).
- Only this module's own children are waited on (`waitpid` per pid):
  it never reaps processes started by others.
- `not_found` when the program is missing, `permission` when it is not
  executable, `invalid` for an empty command or a `\0` in an argument;
  these are reported by the call, not as a child that exits with 127.

## Technical design

- **Mixed module:** `native.c` (and shared C in `src/std/process/`) does
  `posix_spawn` with file actions (pipes, `/dev/null`, `chdir` via
  `posix_spawn_file_actions_addchdir_np`, supported by musl), process
  groups, `poll` over the pipes with the deadline, `waitpid` per pid and
  `kill`; `process.lua` builds options, results and the child API.
- The process pool of `luna test` (`luna.internal.pool`) moves onto this
  C, so the test runner and user programs share one implementation;
  the pool stops using `waitpid(-1)`.
- The signal forwarding keeps the child groups in a fixed-size array
  that the handler only reads (`kill`, `signal` and `raise` are
  async-signal-safe); registering and removing a group blocks the
  signals meanwhile.
- `PATH` lookup follows `execvp`'s rules (empty components mean the
  current directory) but is done before spawning, so a missing program is
  an error of the call.

## Testing strategy

`tests/std/process_test.lua`, using `luna` itself as the child program
(`luna run <script>` with small scripts written to the test's temp dir;
`env.executable()` under `luna test`, `$LUNA` in a built binary) so it
needs nothing from the host:

- arguments with spaces, quotes, `$`, empty strings, arrive unchanged;
- exit codes, signals (`signal`), `ok`; `output` success and each failure
  (`exit` with stderr in the message, `timeout`);
- 10 MB through stdin and back through stdout and stderr at once (no
  deadlock);
- `cwd`, `env` merging, `false` removal, `clear_env`; `PATH` lookup,
  `which`, `not_found`, `permission`;
- timeout of a program whose child sleeps: both are gone, within
  `timeout + grace`; `grace` respected by a program that handles `TERM`;
- `INT` sent to Luna while it waits on a child with a timeout (and while
  it holds a spawned one): Luna dies of `INT` and no process of either
  tree survives; the same for `luna test` with a hanging file;
- `spawn`: write/close_stdin/read/lines/wait/kill, `wait` with a timeout,
  collected handle stops the child, `detach`;
- `exec` in a child luna script replaces it;
- `luna test` (which uses the shared pool) keeps passing, `-j` and
  `--timeout` included.

The same file runs in a built binary on the three targets.

## Boundaries

- **Always:** argument arrays; timeouts that stop the group.
- **Ask first:** a shell helper (`process.shell("…")`).
- **Never:** run through `/bin/sh` implicitly; reap a pid that is not ours.

## Success criteria

1. No deadlock and no zombie in any test, including 10 MB both ways.
2. A timeout leaves no process of the tree alive.
3. The same behavior in `luna run` and in binaries on the three targets.
4. `luna test` runs on the shared implementation.

## Decisions

1. `run` returns a result for any exit status; `output` is the strict
   one (Go's `cmd.Run` vs `cmd.Output`, Python's `check=`).
2. `stdin` defaults to `/dev/null` (a program never waits on the
   terminal by surprise); capture is the default for output.
3. A process group only with a timeout, and terminal signals forwarded
   to it, so Ctrl-C ends Luna and every child in both cases. The same code
   serves `luna test`, whose files run in their own groups.
4. Pipelines (`a | b`) and a shell helper are out of this round.

### Taken during implementation

5. **One `poll` loop** (`drain`) feeds stdin and drains the captured
   outputs with growable C buffers (two `luaL_Buffer`s cannot be open at
   once), then waits for the exit: blocking `waitpid` without a deadline,
   5 ms `WNOHANG` steps with one. Output a grandchild keeps open is waited
   for until EOF, as Go and Python do; a timeout ends that wait too.
6. **SIGPIPE** is blocked only around each write to a child's stdin and
   consumed if raised: Luna never dies when a child closes its stdin, and
   the program's own disposition of SIGPIPE is never changed.
7. **Inherited descriptors**: before spawning, every descriptor above 2
   listed in `/proc/self/fd` is marked `FD_CLOEXEC` (`io.open` uses
   `fopen` without `e`); children start with an empty signal mask and the
   default disposition for INT, TERM, HUP, QUIT and PIPE.
8. The forwarding handler restores Luna's previous disposition and raises
   the signal again, so a program that never changed it dies of it, as
   without children. Groups are registered with the forwarded signals
   blocked, so no signal can arrive between the spawn and the
   registration.
9. `PATH` unset means execvp's default, `/usr/local/bin:/bin:/usr/bin`.
   `which` only returns regular, executable files.
10. `output`'s message ends with up to 5 lines of stderr. `ESRCH` maps to
    `not_found` (`process.kill` of a process that is gone).
11. `child:read` and `child:lines` share one pending buffer per child, so
    they can be mixed without losing bytes. `wait` never closes stdin: a
    program reading its input to the end needs `close_stdin` first.
    Streams opened with `"pipe"` are not read by `wait`; a program that
    fills one blocks until it is read, as with any pipe.
12. The Ctrl-C test reproduces a terminal: a detached parent (its own
    session and group) with one child in its group and one with a timeout,
    and `INT` to the parent's whole group. Without the forwarding, the
    child with a timeout survives (checked).
13. **`group` for `spawn`** (added for `luna test`, useful to any program
    that manages jobs): what `run` does with a timeout, for a handle the
    caller supervises itself.
14. luna's own jobs (`luna build`'s compile and link steps:
    `luna.cmd.build.jobs`; `luna test`'s files) run on `@std.process`;
    `luna.internal` has no process code left.
15. A detached child that is never waited on stays a zombie until Luna
    exits, like any unwaited child: `detach` means "not stopped", not
    "not a child" (`posix_spawn` cannot double-fork). Every other child is
    reaped by `wait`, `run` or its handle's collection.
16. `spawn`'s `files` passes descriptors: the child has them as 3, 4…
    (at most 64). Each is first copied above 100 in the parent, so the
    copies into 3, 4… never overwrite a source (for @std.http's workers).
