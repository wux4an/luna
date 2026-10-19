# Spec: `@std.signal`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-signal`, decision 4).

## Objective

Handle Unix signals from Lua safely: clean up on Ctrl-C and SIGTERM,
react to SIGWINCH (terminal resize) and SIGHUP (reload), ignore SIGPIPE
— without the undefined behavior of running Lua inside a C signal
handler.

## API

```lua
local signal = require("@std.signal")

signal.on("INT", function() print("bye"); os.exit(130) end)
signal.on("WINCH", function() redraw() end)
signal.ignore("PIPE")
signal.default("INT")
signal.raise("USR1")
```

| Function | Result |
|---|---|
| `signal.on(name, fn)` | Installs a handler; returns the previous one (a function, `"ignore"` or `"default"`) |
| `signal.ignore(name)`, `signal.default(name)` | |
| `signal.restore(name, disposition)` | Sets what `on`/`ignore`/`default` returned |
| `signal.raise(name)` | Sends the signal to this process |
| `signal.dispatch()` | Runs the pending handlers now (from a coroutine) |
| `signal.names()` | The names luna handles: `INT`, `TERM`, `HUP`, `QUIT`, `USR1`, `USR2`, `WINCH`, `PIPE`, `ALRM`, `CHLD`, `CONT`, `TSTP` |

## Behavior

- The C handler only records the signal; the Lua handler runs at the
  next safe point of the Lua program (a debug hook set by the C handler,
  exactly how `lua.c` turns SIGINT into an error), so handlers may do
  anything Lua code may.
- A handler that raises propagates the error from the code it
  interrupted.
- Signals that arrive while Lua waits in C (a sleep, a read) are
  handled when that call returns; luna's own blocking calls retry on
  EINTR, so they are not broken by a handled signal.
- `KILL` and `STOP` cannot be handled (an error).
- Handlers are per process; `@std.process` children start with the
  default dispositions.

## Technical design

Mixed module: a small C core (`sigaction`, a `sig_atomic_t` set of
pending signals, `lua_sethook` from the handler) and a Lua API. Round 4
adds delivery through `async` (a task can wait for a signal).

## Testing strategy

`tests/std/signal_test.lua`: handlers for `USR1`/`USR2` raised by the
process itself, ordering and replacement, `ignore`/`default`, errors
from handlers, a child (`@std.process`) sending SIGTERM to a luna
program that cleans up and exits with the handler's code, SIGINT during a
`time.sleep`. Runs as a binary on the three targets (qemu forwards
signals).

## Success criteria

1. A program in a long computation runs its INT handler within
   milliseconds of the signal.

## Decisions

1. Safe-point delivery through a hook (map review), not a signal-safe
   subset of Lua.

### Taken during implementation

2. **The hook goes on the main thread.** Lua 5.1 hooks are per thread
   and nothing records which one is running, so a signal received while
   a coroutine runs is handled when the main thread runs again;
   `signal.dispatch()` handles it inside the coroutine. Pending signals
   run in the order of `names()`, and the same signal received twice
   before its handler runs runs it once (as POSIX standard signals do).
3. **The program's hook is kept**: the C handler saves the hook it finds
   (`debug.sethook`) and the dispatch puts it back before running the
   handlers. Whether a dispatch is pending is the installed hook itself,
   not a flag, so replacing the hook cannot leave a signal stuck.
4. **Handlers that raise do not lose signals**: before each handler
   runs, the hook is armed again if other signals are still pending.
5. **`SA_RESTART`**: a handled signal never makes a read or a write fail
   with EINTR (`time.sleep` already resumed its remaining time).
6. **`restore`** was added so a library can put back what it found.
7. **@std.process** forwards INT, TERM, HUP and QUIT to its child
   process groups while they live, and restored the previous disposition
   when the last one ended, overwriting a handler installed meanwhile:
   it now restores only if its forwarding handler is still in place.
