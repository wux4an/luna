# Spec: Symbiosis (`luna bridge`, the SDK, `@std.bridge`)

Status: **implemented** (B1 to B7 of tasks/bridge/todo.md, 2026-12-05; docs and review: B8). Roadmap: item 6.3 of `tasks/roadmap.md`. The proposal and the user's
answers to its open questions are in `tasks/symbiosis.md`; this spec settles them.

## Objective

Programs that embed their own Lua (LÖVE, Cuberite, Neovim, game mods) cannot run luna, so their
scripts lack @std. With symbiosis, luna runs beside the engine as a separate process, the *host*. The
engine's scripts reach it through a plain Lua SDK:

```lua
local luna = require("luna")
luna.setup()                                  -- optional: require("@std.x") works in the engine
local json = require("@std.json")             -- or luna.std.json
local db = luna.std.sqlite.open("save.db")    -- a handle: the connection lives in luna
db:exec("CREATE TABLE IF NOT EXISTS scores (name TEXT, points INTEGER)")
print(json.encode({ ok = true }))
```

Who: game and plugin developers on those engines, and libraries (bridge packages) that ship what a given engine needs.

## The user's answers (2026-12-05)

1. The command is `luna bridge`.
2. Both `luna.std.x` and `require("@std.x")`. The second needs `luna.setup()`, which adds a searcher.
3. Engines without `os` and `io` (sandboxed mods) are not supported. The SDK raises a clear error at
   `require("luna")`.
4. One luna host per app, shared by all of that app's engine instances. Each instance is a client with
   its own sandbox.
5. LÖVE and Cuberite get bridge packages in their own repositories (github.com/lunaboxhq/love_bridge and
   github.com/lunaboxhq/cuberite_bridge), tested against the real engines there. luna itself has no adapter for any
   engine: it stays generic.
6. Proxies do what is practical: methods only. A handle's fields are not proxied; data comes back by
   value.

## Command line

```
luna bridge init [dir]                    write the SDK into an engine's project
luna bridge serve [--dev] [--detach]     run the host for the project in the current directory
luna bridge add <lib>…                   luna add, for the bridge's luna-side libraries
luna bridge bundle [-t os/arch]…         a luna binary that holds only what the bridge uses
```

- **`init`** writes:
  - `luna/init.lua` (the SDK);
  - the `bridge/` directory for the luna-side modules;
  - a `[bridge]` table in the project's `Luna.toml` (created if missing, with `luna init`'s rules:
    nothing is overwritten).

  The `[bridge]` keys are `std` (extra @std modules for `bundle`) and `modules` (the luna-side directory,
  default `bridge/`). `init` takes no engine: luna knows none.
- **`serve`** runs the host for the app: the project directory holding `Luna.toml`.
  - It creates `<runtime dir>/luna-bridge-<hash of the root>/` with mode 0700. The runtime dir is
    `$XDG_RUNTIME_DIR`, else `<cache>/run`.
  - Inside it: the `token` (0600, random), and a FIFO pair per client.
  - A second `serve` for the same app finds the running host and exits 0, which makes the SDK's
    `"auto"` start safe.
  - `--detach` runs it in the background, with the log in `<dir>/log`.
  - `--dev` reloads luna-side modules when they change (the watch machinery of `luna run --watch`) and
    logs every call.
  - The host ends when its last client leaves, after a 10 s grace, unless it was started without
    `--detach`.
- **`add`** is `luna add` run on the bridge's project: how a bridge package is installed.
- **`bundle`** builds `luna bridge serve` as a standalone binary with:
  - the runtime;
  - the @std modules the engine's scripts use: found by a scan of the engine's `.lua` files for
    `luna.std.<name>` and `require("@std.<name>")` with literal names, plus `[bridge] std`;
  - the luna-side modules.

  Output: `luna/bin/luna-<os>-<arch>`. The SDK's `"auto"` prefers that binary.

## The SDK (`luna/init.lua`)

- **One file, core Lua only.** It uses `io`, `os`, `string`, `table` and `math`. It needs no C module
  and no `load` of data. It runs on Lua 5.1, 5.2, 5.3, 5.4 and LuaJIT: no `goto`, no `//`, no bit
  operators.
- **`luna.config{server = "auto" | "attach", luna = "<path to luna>", timeout = seconds}`**, called
  before the first call.
  - `"auto"` (the default) starts the host once with `os.execute` (`luna bridge serve --detach`), then
    attaches.
  - `"attach"` expects a running host.
- **`luna.std.<module>.<function>(…)`** is a lazy proxy. The first call connects.
- **`luna.setup()`** adds a searcher to `package.loaders` (or `package.searchers`) that answers
  `@std.<name>` with the proxy.
- **`luna.call(name, ...)`** calls a function of the bridge's luna-side modules (`bridge/scores.lua`'s
  `top`: `luna.call("scores.top", 10)`). **`luna.run(code, ...)`** runs a chunk in the client's
  sandbox.
- **`luna.async(fn, ...)`** returns a job at once (`job:done()`, `job:result()`).
  **`luna.update()`** reads finished answers and serves the engine's exposed functions; a frame loop
  calls it.
- **`luna.expose(name, fn)`** offers an engine function to luna-side code.
- **`luna.use("<package>/<module>")`** loads the engine side of a bridge package (see "Bridge packages").
- **`luna.close()`** says goodbye. Handles are released by `handle:close()`, by `luna.release(h)`, or
  by `__gc` where the engine has it.
- **Errors** follow @std's convention across the bridge. A function that returns
  `nil, message, code` returns the same in the engine. An error raised on the luna side raises in the
  engine with luna's message and `[luna]` in front.

### Values crossing

- **Copied:** nil, booleans, numbers, strings, and tables of those. Tables are trees with no cycles and
  no metatables. An int64 from luna reaches the engine as a tagged value (`luna.int64`, a table with a `value`
  holding the digits, whose `tostring` is them: the SDK has no int64 type); sending one back gives luna an
  int64 (decision 12).
- **Handles:** a value that cannot be copied (userdata, a table with a metatable, a function) stays
  on the luna side. The engine gets a proxy: a table with a metatable whose methods are
  calls, stamped with its connection (decision 12). Fields are not proxied (answer 6).
- **Functions going into luna:** engine functions passed as arguments become callback handles. Luna
  calls them back while the engine waits or in `luna.update()`.

## Transport and protocol

- **Two FIFOs per client.** `req` (engine → luna) and `res` (luna → engine) are created by the host on
  `hello`. The engine first writes to the shared `connect` FIFO a line
  `<token> <client id> <engine Lua version>`. The host then creates `c<id>.req` and `c<id>.res`, and
  the SDK opens them with `io.open`.
- **Messages:** `<length>\n<payload>`. The payload is a Lua table literal of data only: strings with
  `%q` quoting, numbers, booleans, nested tables. Both sides read it with a strict parser, never
  `load`.
- **Fields:** each message has an `id`, a `kind` (`call`, `result`, `error`, `callback`, `release`,
  `bye`) and fields per kind.
- **Waiting without blocking:** the host writes `c<id>.ready`, a counter of the answers waiting, next
  to the FIFOs. `luna.update()` reads that file and reads the FIFO only when it says there is
  something.
- **Who may connect:** the token is in a 0600 file inside a 0700 directory, so only the same user can
  connect. A wrong token is dropped without an answer.
- **Clients:** each one has its own @std.sandbox box (`path = true` with the bridge's modules
  directory, every @std module). The box's tasks run between messages.
- **Windows:** named pipes `\\.\pipe\luna-bridge-<hash>-<name>` (`src/std/fs/fifo_windows.c`); decision 20 says how a client's death is noticed.

## `@std.bridge` (luna side)

Code running in a client's box can reach its engine:

```lua
local bridge = require("@std.bridge")
local x, y = bridge.engine.player_pos(7)     -- a function the engine exposed
bridge.client()                               -- the client's id and engine version
```

A call blocks the box's task until the engine answers. Outside a bridge host,
`bridge.engine.x()` raises "not in a bridge".

## Bridge packages

luna knows no engine. What a given engine needs (its API offered to luna-side code, its annotations) is a
**bridge package**: an ordinary luna library (internals/specs/dependencies.md: a git repository named
`<host>/<owner>/<repository>`, with a `Luna.toml` whose `[package]` names it) that follows one contract. The
first two are `github.com/lunaboxhq/love_bridge` (LÖVE) and `github.com/lunaboxhq/cuberite_bridge` (Cuberite), each in
a repository of its own and tested against the real engine there.

**The contract.** A package gives a module `<module>` (its name, such as `love_bridge`) and:

- **The luna side**: `<module>.lua` in the package's modules directory (`src/` by default). An ordinary luna
  module with LuaLS annotations of what the engine offers, so `local love = require("love_bridge")` in
  `bridge/*.lua` gets completion. It calls the engine with `@std.bridge`'s `bridge.engine.<name>(…)`.
- **The engine side**: `<module>/engine.lua` (`src/<module>/engine.lua`; the luna module `<module>.engine`).
  It is a chunk of core Lua, run by `luna.use` in the engine, with the SDK as its `...`
  (`local luna = ...`); it calls `luna.expose` for the engine's API and returns a value (a function to call from
  the engine, a table). The luna side never requires it.

A project installs it with `luna bridge add github.com/lunaboxhq/love_bridge` (a dependency, in `Luna.lock` and in
the mirror `.luna/deps/`), and the engine's scripts load its engine side:

```lua
local luna = require("luna")
local love_bridge = luna.use("github.com/lunaboxhq/love_bridge/love_bridge")   -- <package>/<module>
love_bridge.install(love)                                                    -- what that package defines
```

`luna.use(spec)` (core Lua, in the SDK):

- splits `spec` into the package (the first three components, or more: the first split that has the file) and
  the module (the rest; dots are slashes), and reads
  `<project root>/.luna/deps/<package directory>/<module>/engine.lua`, the package directory being the
  mirror's (one component, characters other than letters, digits, `.`, `_`, `~` and `-` written `%XX`:
  `github.com%2Flunaboxhq%2Flove_bridge`);
- refuses a `spec` with `..`, a leading `/` or a component that is not letters, digits, `.`, `_`, `~` or `-`;
- loads the file with `loadfile` (nothing else is read, no `load` of strings), runs it once with the SDK as
  its argument, and returns its first result (the same value on the next calls);
- raises `[luna] use: no engine side for <spec> …: run luna bridge add <package>` when the file is not there.

The project root is the SDK's (decision 15). The mirror is luna's: `luna bridge add`, `luna tidy` and any
fetch rewrite it from `Luna.lock`.

## Project structure

```
src/cmd/bridge/bridge.lua      the cli.command group (init, serve, add, bundle)
src/cmd/bridge/scaffold.lua    init
src/cmd/bridge/host.lua        serve: the directory, connect FIFO, clients, boxes, the loop on @std.async
src/cmd/bridge/wire.lua        the protocol: framing, the data writer and strict reader (shared text with the SDK)
src/cmd/bridge/sdk/init.lua    the SDK as written by init (core Lua; its reader/writer kept in step with wire.lua)
src/cmd/bridge/bundle.lua      the scan and the build
src/std/bridge/bridge.lua      @std.bridge
tests/bridge/                  unit (wire, scan) and end to end: a plain Lua 5.1 interpreter compiled from
                               deps/lua-5.1.5 with `luna cc` plays the engine (core Lua only, no luna inside)
```

## Testing strategy

- **Wire:** round trips, a malformed or hostile payload refused, no `load`, size limits (16 MiB per
  message).
- **End to end with a foreign interpreter.**
  - The stand-in engine is a plain Lua 5.1 built by the test from `deps/lua-5.1.5` with `./luna cc`.
  - It runs `require("luna")`:
    - calls of `luna.std`, `@std.x` after `setup()`;
    - handles (sqlite), errors both ways (returns and raises);
    - `luna.call`, `luna.run`, async jobs with `update`;
    - an exposed function called from `@std.bridge`.
  - Connections: two clients of one app share one host with separate boxes; `auto` starts the host; a
    second `serve` exits 0; the host leaves after the last client; a wrong token is refused.
- **Bridge packages:** a fixture package served by the dependency tests' local git host, installed with
  `luna bridge add`, loaded by `luna.use` under the stand-in engine and called from luna-side code; the refusals
  of `luna.use`. luna's tests name no real engine: LÖVE's and Cuberite's packages are tested against the real
  engines in their own repositories.
- **`bundle`:** the scan finds the modules, and the binary serves a client.
- Tests run with an empty environment, as the existing suites do.

## Boundaries

- Always:
  - the SDK is core Lua;
  - the engine never `load`s what luna sends;
  - one box per client.
- Ask first: a socket transport for engines that have sockets (LÖVE has `socket`); Windows.
- Never:
  - engines without `os`/`io`;
  - proxied fields;
  - a C module in the SDK.

## Decisions

1. FIFOs and a ready file, not sockets (2026-12-05). Core Lua has no sockets, and FIFOs are files that
   `io.open` reaches.
2. luna has no built-in adapters (revised 2026-12-05). `luna bridge init` is generic; what an engine needs is a
   bridge package (a luna library with an engine side, "Bridge packages"), installed with `luna bridge add`
   and loaded by `luna.use`. The LÖVE and Cuberite packages live in repositories of their own.
3. **The wire and the host live in `@std.bridge`'s internal parts** (2026-12-05): `src/std/bridge/internal/{wire,host,server}.lua`,
   not `src/cmd/bridge/`. A box requires them from a string and a bundled binary is built from @std alone
   (`luna.*` modules never go into a binary), so they are @std code. `src/cmd/bridge/` holds the command
   group, `init`, the scan and the build. `@std.bridge.main(arg)` is the public door the bundled
   program calls (an internal part cannot be required by a program).
4. **A client is a thread with a box, and the box runs the whole server** (2026-12-05). The host's main task
   only reads `connect`, makes the FIFOs and starts an `async.thread` per client; the thread makes a
   `@std.sandbox` box and runs `server.run` in it as its main chunk. Calls are tasks of the box (a call that
   waits, or that calls the engine, never blocks another), and `bridge.engine.x()` writes a `callback` frame
   and waits on an event that the reader fills. So "the host never blocks on one client" holds with no
   polling of boxes. `sandbox.new` gained `internal`, a list of internal parts the box may require (the box
   refuses every `.internal.` module otherwise).
5. **Pipes** (2026-12-05): the host opens each FIFO read-write and non-blocking (`fs.fifo`, new in @std.fs
   with `fs.mkfifo`), so opens never block and a closing client is no end of file. The SDK opens `connect`
   for append, and the `c<id>.res`/`.req` pipes with `io.open` once they exist (it polls, with the timeout).
   `luna.update()` reads `c<id>.ready` (a 12 digit counter of the messages the host wrote, rewritten before
   each frame so that a large frame never waits for the counter) and reads the pipe only while the counter is
   ahead of what it consumed. A blocking wait (a call's answer) reads the pipe directly, serving `callback`
   frames and keeping answers of other ids.
6. **The directory** is `<runtime dir>/luna-bridge-<hash of the root>`, the runtime dir being `$XDG_RUNTIME_DIR`
   else `<luna's cache>/run` (`$LUNA_CACHE_DIR`, `$XDG_CACHE_HOME/luna`, `~/.cache/luna`). The hash is two
   32-bit polynomial hashes computed in doubles (the SDK has no bit operators); it names a directory and is
   no secret. The project's directory is written into the SDK by `init` (`local ROOT`); `luna.config{root=…}`,
   `$LUNA_BRIDGE_ROOT` or `luna.config{dir=…}` override it. A host is alive when `pid` holds the pid and the
   start time (field 22 of `/proc/<pid>/stat`) of a live process (Linux only): a process that reuses the pid
   has another start time (decision 13).
7. **Values** (2026-12-05): a table is data when it has no metatable or only a marking one (no `__index`,
   `__newindex`, `__call`, `__len`, `__metatable`, `__gc`, `__eq`, `__pairs`: json's arrays are data);
   otherwise, with userdata, functions and coroutines, it is a handle. Handles are named by an integer of the
   client, released by `release` frames or `handle:close()` (which calls the object's own `close` first); a
   handle's `__gc` releases it where the engine's Lua has table finalizers. Engine functions passed as arguments
   are never released before `luna.close()` (the host cannot tell when luna drops them). int64 crosses as
   a tagged value (decision 12) and comes back signed. A constant of a module (`luna.std.math.pi`) cannot be read:
   only calls cross (answer 6).
8. **Errors**: a luna-side raise is `kind = "error"` and the SDK raises `[luna] <message>` with level 0; a
   returned `nil, message, code` is an ordinary result. The engine's own error inside an exposed function
   comes back to luna as a raise.
9. **Lifetime** (2026-12-05): `serve --detach` starts the same command in a child with `LUNA_BRIDGE_CHILD=1`
   (detached, no stdio) and waits for the pid file; that child leaves 10 s after its last client (or after
   starting, with none). `LUNA_BRIDGE_GRACE` changes the 10 s (the tests use 1). A foreground `serve` stays
   until it is stopped; SIGTERM and SIGINT remove the directory. A client that dies without `bye`
   is noticed (decision 14). A stale directory (no live host) is replaced by the next `serve` (decision 13).
10. **`bundle`** (2026-12-05) writes a generated entry beside the luna-side modules
   (`<modules>/luna_bridge_entry.lua`, removed after), whose never-called function requires `@std.bridge`'s
   host parts, every scanned @std module and every luna-side module by literal name, so that `luna build`
   links them; the clients' boxes find them in the program's preload. The scan is by text over the project's
   `.lua` files (not hidden directories, not `dist`): `luna.std.<chain>` and literal `require("@std.<chain>")`,
   each reduced to the longest name that is a module. The SDK's auto start prefers `luna/bin/luna-<os>-<arch>`
   when one exists and `luna.config{luna=…}` is not given. `--dev` does not watch inside a bundled binary
   (its modules are embedded).
11. **`--dev`** (2026-12-05): the host watches the modules directory and writes a counter to `<dir>/gen`;
   each box reads it before a call and forgets the modules it loaded since it started (everything but @std),
   so the next call loads them again. Calls and reloads are logged to `<dir>/log` and to the host's stderr.

12. **Control values are tagged, and data is escaped** (review fix, 2026-12-05). Handles, callbacks and int64
    travel as `{__luna = "handle", id}`, `{__luna = "callback", id}` and `{__luna = "int64", value}`; a data table
    that has a `__luna` key of its own travels as `{__luna = "table", value = data}`, so data is never taken for a
    control value (`json.decode('{"__handle":3}')` is a table). A tag that is not understood, or with other keys,
    is an error. The SDK stamps each proxy with its connection: a handle of a closed connection raises
    `handle of a closed connection` instead of reaching a new connection's handle of the same number. An int64
    reaches the engine as `luna.int64` (a table with `value`) and goes back as an int64. Results are counted
    with `select("#")`, so trailing nils arrive. A reply that cannot be encoded (over 16 MiB, nested too deep)
    is replaced by a short `error` reply, in both directions.
13. **Liveness and the claim of the directory** (review fix). `pid` holds `<pid> <start time>`; the host, the
    SDK and the clients' checks compare both. The host builds its directory complete (with `pid`) beside the real
    one and renames it into place, so a directory that exists names its host and nobody sees one half made. A
    directory whose host is dead is replaced under a lock (a directory made by `mkdir`; a lock older than 30 s
    is taken as abandoned); a live host's is never touched, so several `serve` started at once over a stale
    directory give exactly one host. The SDK opens `connect` and `req` read-write (`r+b`), so a write never meets
    a closed pipe (SIGPIPE would kill the engine) and nothing blocks while opening; it looks at the host's pid
    before each send, and an end of file on `res` is "the host is gone". It waits for `c<id>.open`, which the box
    writes once it holds both pipes, before opening `res` read-only, and polls with a pause (`sleep`, growing to
    0.2 s) under the configured timeout. Open point: a host that dies in the instant between that file and the
    open of `res`, or in the middle of a write larger than the pipe's buffer, leaves the engine waiting (core Lua
    has no timeout on a blocking pipe).
14. **Clients that vanish** (review fix). `hello` carries the engine's pid and start time (read from
    `/proc/self/stat`); the host checks every second and sends a `bye` to a dead client's request pipe, which
    closes its box and handles; the grace period counts from the last client. Malformed frames (not a table, an
    unknown kind, a call without `id` or `op`, a release without a handle) end the client with a log line, never
    the host.
15. **Where the SDK finds the project** (review fix): `luna.config{root}`, `$LUNA_BRIDGE_ROOT`, the directory
    that holds `luna/init.lua` (from `debug.getinfo`, else the current directory when it has `luna/init.lua`),
    then the `ROOT` that `init` wrote (written with `%q`). A host that is alive for any of them is used; a
    start uses the first, and looks for `luna/bin/luna-<os>-<arch>` under it. A project reached through a
    symlink hashes by its real path in the host: give `luna.config{root = <real path>}`.
16. **Luna-side modules**: a module that fails to load reports its own error; a name that is a value is
    "x is a table, not a function"; an @std module the host lacks says to add it to `[bridge] std`. `bundle`
    strips comments before it scans.
17. **`luna bridge init`** reads `Luna.toml` as a table (an indented `[bridge]` is found, nothing is added
    twice) and makes a directory argument that does not exist.
18. **`luna.run` runs in the box** (review fix): the server is @std code and runs with the real globals, so a chunk
    compiled by its own `loadstring` got them too (`require("luna.internal")`, `debug`). The host hands the server
    the box's `loadstring`, which compiles for the box's environment. Luna-side modules (`luna.call`) are the
    project's own code and are loaded by the host's `require`, with its rights.
19. **Bridge packages** (2026-12-05): the engine side of a package is its module's `engine.lua`, a file of the
    package's modules directory, so the mirror holds it with no new rule; `luna.use` finds it by the mirror's
    layout and reads it with `loadfile`. The error codes of `luna bridge` are E1401 to E1404 (no project, host
    failed, write failed, bundle failed).
20. **Client liveness on Windows** (2026-12-09). A POSIX client names its process (pid and start time) and the host
    asks the system. The SDK in plain Lua has no pid on Windows (it sends `0 0`), so the host asks the pipe instead:
    a client holds its request pipe open while it lives, and `fifo:gone()` is true once a client that was connected
    has broken its end (`PeekNamedPipe` fails only after the data it left is read, so a goodbye is never lost). Two
    things differ from a FIFO, and both were bugs: (a) a FIFO opened `r+` reads back what the host writes into it,
    so the host used to drop a dead client by writing a `bye` into its request pipe; a pipe's server end writes
    toward the client, so on Windows the box notices by itself (its read returns nothing and `req:gone()` is true:
    reason "the client is gone") and the host only logs; (b) a server pipe takes no write until its client has
    connected, so the box sends its welcome from a task of its own: a client that never opens its answer pipe (the
    malformed frames test) is still read, judged and dropped. The `--dev` generation file is written again when a
    box is reading it (Windows refuses the replacement), and a box that cannot read it keeps the last generation.
21. **The SDK waits with the engine's sleep** (2026-12-09). Core Lua on Windows cannot wait: `cmd`'s sleeps are whole
    seconds, `ping -w` costs a `cmd` and a `ping` per tick (and flashes a console window in an engine with a window,
    LÖVE), and the clock-reading loop the SDK had keeps a core busy. `luna.config{ sleep = fn }` takes the engine's
    own sleep (`love.timer.sleep`, a package's `engine.lua` sets it) and the SDK uses it on every system. Without one,
    POSIX keeps `os.execute("sleep …")` and Windows keeps the clock-reading loop (the least bad option: it spawns
    nothing; a longer polling interval would not lessen the spin, so it is not used), which the guide states. The
    test engine has a `sleep` of its own (a C function the stand-in's `lua.c` is given) and passes it, so the check
    that waiting is not a busy loop reads the engine's CPU time on every system: `@std.process` results carry
    `cpu` (user plus system seconds: `wait4`'s rusage, `GetProcessTimes`), because `os.clock` is the wall time on
    Windows.
