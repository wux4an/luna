# Spec: `@std.sandbox`

Status: **draft** (2026-12-04). Roadmap: item 6.1 of `tasks/roadmap.md` (the REPL runs on it), and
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
| `closed` | The box was closed |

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
- Never: `debug` in a box, bytecode into a box, a shared object loaded.

## Decisions

1. A separate `lua_State`, not `setfenv` on one state (2026-12-04). Only a separate state gives a
   memory limit, a hook that cannot be removed, and metatables of strings the box cannot change for the
   program. It costs about 50 KB and 0.3 ms per box.
