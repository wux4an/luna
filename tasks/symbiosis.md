# Symbiosis: luna inside other Lua engines (proposal)

Status: an idea for feedback, not a spec. Nothing here is decided; the
open questions are at the end. The spec (internals/specs/luna-bridge.md)
settles them: luna knows no engine, and what an engine needs is a bridge
package (the "Adapters" paragraph below is the first idea, superseded).

## The problem

Many programs embed their own Lua: LÖVE (LuaJIT), Cuberite (Lua 5.1),
Neovim (LuaJIT), Defold, Garry's Mod, OpenResty, game mods and editor
plugins. Their scripts cannot use luna: the engine owns the interpreter,
its version and its C modules. They also lack most of what @std gives:
HTTP, SQLite, JSON, crypto, regex, archives, async.

## The idea

Luna runs beside the engine as a separate process, and the engine's
scripts talk to it through a small SDK, one plain Lua file:

```lua
local luna = require("luna")

local json = luna.std.json
local db = luna.std.sqlite.open("save.db")
db:exec("CREATE TABLE IF NOT EXISTS scores (name TEXT, points INTEGER)")
print(json.encode({ ok = true }))
```

The script feels as if @std were local. Each call is a message to the
luna process, which runs it and answers.

```
engine (LÖVE, Cuberite, …)                 luna process (the "host")
┌────────────────────────────┐    pipes    ┌──────────────────────────────┐
│ game.lua                   │ ──────────► │ luna bridge serve            │
│   require("luna")  (SDK)   │ ◄────────── │   @std, the project's        │
│   luna.std.json.encode(x)  │  messages   │   modules, a sandbox per app │
└────────────────────────────┘             └──────────────────────────────┘
```

## The command line

The working name of the command is `luna bridge`; "symbiosis" stays the
feature's name. Other names to weigh: `luna sym`, `luna host`,
`luna embed`. `bridge` says what it is to someone who has never heard of
it.

| Command | What it does |
|---|---|
| `luna bridge init [dir]` | Writes the SDK into the engine's project (`luna/init.lua`), a `Luna.toml` section `[bridge]` and the `bridge/` directory; it knows no engine |
| `luna bridge serve` | Runs the luna side: the engine's SDK connects to it |
| `luna bridge serve --dev` | The same, reloading the project's luna-side modules when they change (`--watch`'s machinery), with a log of every call |
| `luna bridge add <lib>` | Adds a luna library or a bridge package to the bridge (`luna add`) |
| `luna bridge bundle` | Builds a standalone luna binary that holds only the @std modules and code the bridge uses (see Bundle) |

## The SDK (`require("luna")`)

One Lua file (or a small folder) that `init` writes, in the subset that
every engine runs: Lua 5.1 syntax, no `goto`, no integer division, no
`//`, no bit operators, works on LuaJIT and 5.1-5.4.

### API

```lua
local luna = require("luna")

luna.config({ server = "auto" })   -- before the first call; "auto" starts luna if it is not running
local i18n = luna.std.i18n         -- a proxy: nothing is sent until it is used
local t = i18n.new({ locale = "es" })
```

- `luna.std.<module>` is a lazy proxy (`__index`): `luna.std.fs.read`
  becomes the call `@std.fs.read` on the luna side.
- `luna.config{…}` (luna's style is lower case; `luna:Config` would be
  the only CamelCase name of the API).
- `luna.install()` optional: adds a searcher to `package.loaders` so that
  `require("@std.json")` works in the engine too, the same name as in
  luna. Of the user's two proposals, `luna.std.x` is the default (no
  global change) and `require("@std.x")` the opt-in.
- `luna.call(name, ...)` calls the project's own luna-side functions
  (`luna.call("scores.top", 10)`), and `luna.run(code)` runs a chunk on
  the luna side (see the sandbox).
- Errors follow @std's convention across the bridge: `nil, message,
  code`; a programming error raises in the engine with luna's message.

### Values that cross

- Copied: nil, booleans, numbers, strings, tables of those (no cycles,
  no metatables). int64 values cross as their text plus a mark.
- Handles: what cannot be copied (a SQLite connection, a file, a server)
  stays in luna and the engine gets a proxy object; its methods are
  calls (`db:exec(...)`), and `db:close()` or the proxy's collection
  (`__gc` where the engine has it, else `luna.release`) frees it.
- Functions: an engine function passed to luna becomes a callback handle
  (see "Luna to engine").

## Transport: only core Lua

The user's requirement: the SDK uses only what bare Lua has, `io` and
`os`, no C module and no extra program.

| Way | Core Lua only | Notes |
|---|---|---|
| Named pipes (FIFOs) | yes: `io.open` on a path | luna creates two FIFOs (`req`, `res`) in a private directory (`0700`); the SDK writes a request, reads the answer. On Windows the same with `\\.\pipe\luna-…` paths. Best fit |
| Files in a mailbox directory | yes | Works everywhere, but polling: slow and wasteful |
| `io.popen` | yes, but one direction | Good to start luna, not to talk to it |
| Sockets | no | Needs LuaSocket or the engine's own; an optional transport when the engine has one (LÖVE has `socket`) |

Starting luna is the one place where a process is unavoidable: with
`server = "auto"` the SDK runs `os.execute("luna bridge serve --detach …")`
once; with `server = "attach"` the user starts `luna bridge serve`
themselves and the SDK only opens the pipes. Engines that forbid `os`
(sandboxed mods) can only attach.

### The protocol

Length-prefixed messages (`<length>\n<payload>`) so a reader never
guesses where one ends. The payload is a small Lua table literal,
written and read by a tiny serializer in the SDK (no `load` of foreign
code on the engine side: a strict reader of data only, as luna doc's
model cache). Each message has an id, so answers and callbacks can
interleave.

A handshake first: the SDK's version, the engine's Lua version, a token
from the private directory (only that user can read it), so another
process cannot drive luna.

## Luna to engine

The other direction: luna-side code asks the engine for something (draw,
read the game's state, a Cuberite player's position).

- The engine exposes functions: `luna.expose("player_pos", function(id) … end)`.
- Luna-side code calls them through `@std.bridge` (a new module of the
  luna side): `bridge.engine.player_pos(7)`.
- The engine answers callbacks only while it is inside the SDK: during
  any call it waits on (the SDK serves callbacks while it waits for its
  own answer), and in `luna.update()`, which a frame loop calls
  (`love.update`). Nothing runs on the engine's thread behind its back.
- Adapters: `luna bridge init love` writes a set of `expose` lines for
  the engine's common API (and its LuaLS annotations), so luna-side code
  gets `bridge.love.graphics.print`. Adapters are libraries, installed
  and updated with `luna add` (which is why this comes after `task` and
  `add`).

## Waiting and frames

A game cannot block its frame on a slow call. Two forms:

```lua
local scores = luna.std.http.client.fetch(url)        -- blocks: fine at load time
local job = luna.async(luna.std.http.client.fetch, url) -- returns at once
function love.update()
  luna.update()                                        -- reads finished answers, serves callbacks
  if job:done() then use(job:result()) end
end
```

A FIFO read blocks in core Lua, so `luna.update()` cannot peek. Luna
writes a small "ready" counter file next to the pipes that the SDK reads
without blocking (`io.open` + `read("*a")`), and only reads the pipe when
answers are waiting. This is the one polling the design keeps, at one
tiny file per frame.

## The sandbox (`@std.sandbox`)

`luna.run(code)` sends a chunk to luna, which runs it in an environment
of its own: the "Lua inside Lua" the user remembers from Python (`exec`
and the `code` module there). In luna it becomes a module:

- `sandbox.new{ env = {…}, std = {"json", "fs"} }`, `box:run(code)`.
- Limits: instructions (a count hook), memory (a custom allocator per
  state, as `async.thread` makes states), time, and which @std modules
  it can require.
- Each bridge client gets its own sandbox: two engine apps never share
  globals.

The REPL (roadmap) and `luna -e` reuse it.

## Bundle

`luna bridge bundle` builds a luna binary for the bridge alone: the
runtime, the @std modules the engine's scripts use, the project's
luna-side modules, and `bridge serve`. The modules come from a scan of
the engine's scripts (`luna.std.<name>` with a literal name, like
`luna build` finds `require`s on bytecode), plus `[bridge] std` in
Luna.toml for what the scan cannot see. The result ships with the game
(`game/luna/luna-linux-amd64`), so players install nothing; the SDK's
`server = "auto"` starts that binary.

## Dependencies on other work

1. `luna task` and `luna add` (bridge packages and libraries are packages).
2. `@std.sandbox` (new, also for the REPL).
3. The bridge command and `@std.bridge`.
4. Windows targets for engines on Windows (planned).

## Open questions

1. The command's name: `bridge`, `sym`, `host`, `embed`?
R: bridge
2. `luna.std.x` only, or also `require("@std.x")` through `luna.install()`?
R: luna.setup() and require("@std.x")
3. Engines without `os` (sandboxed mods): attach-only, or not supported?
R: Not supported
4. One luna process per engine instance, or one shared by several apps
   (a daemon with a sandbox per client)?
R: Uno compartido, osea para la misma app.
5. Which engines get a bridge package first: LÖVE and Cuberite?
R: LÖVE y Cuberite get bridge packages in their own repositories, tested against the real engines there.
6. How far proxies go: methods only, or also fields (`conn.closed`),
   which costs a round trip per read?
R: Lo más práctico, fácil y rápido de implementar

