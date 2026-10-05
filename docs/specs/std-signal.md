# Spec: `@std.signal`

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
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
| `signal.raise(name)` | Sends the signal to this process |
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
