# Spec: `luna build`

Status: **implemented** (Linux musl: x86_64, aarch64, riscv64). Plan and
tasks: `tasks/archive/luna-build/`. Tests: `tests/build/`.

## Objective

`luna build app.lua` produces **a static executable** that runs `app.lua`
and its Lua modules on any machine of the chosen target, without Lua,
without luna and without anything installed. It is Luna's core promise ("Write Lua. Ship a
binary") and the basis of `luna test`, `@std.embed` and the native modules.

User: someone who writes a Lua program and wants to distribute it as a single
file, for their machine or for another architecture.

The resulting binary behaves **just like `luna run app.lua`**: same
Lua 5.1.5, same `arg` table, same traceback and exit code on an
error.

## Scope

**In:**
- `luna build <file.lua> [-o output] [--target <t>] [-O size|speed|debug]`
- Static resolution of `require` of local Lua modules, recursive.
- Bytecode generated inside luna (no external `luac`).
- Runtime (Lua VM + entry) compiled per target with the embedded compiler
  and **cached**.
- Targets: the three current Linux-musl ones (x86_64, aarch64, riscv64).

**Out (their own specs later):**
- `embed/` and `@std.embed`; native `@std` modules (none is linkable
  yet: `@std.cc` only makes sense inside luna). Both done since:
  [`std.md`](std.md), [`std-embed.md`](std-embed.md).
- Project mode (`Luna.toml`, `luna build` without arguments): depends on
  `luna init`.
- 32-bit, big-endian, Windows, macOS and Wasm targets.
- `--watch`, `luna test`.

## Behavior

### Command line

```
luna build <input.lua> [options]

  -o, --output <path>     output binary (default: the input's name without .lua, in the cwd)
  -t, --target <target>   default: host. Accepts os/arch (linux/amd64, linux/arm64, linux/rv64),
                          a bare arch (arm64) or a triple (aarch64-linux-musl)
  -O, --optimize <mode>   speed (default) | size | debug
  -v, --verbose           show each step and each compiler command
```

Exit code 0 if the binary was produced; non-zero with a
`luna build: <cause>` message otherwise. A partial binary is never left
at the output path (it is written to a temporary file and renamed).

### Module resolution

- `require`s are detected with the **real Lua 5.1.5 parser**, not with
  regexes or a custom lexer: every file is compiled anyway to get its
  bytecode, and on the compiled function a literal `require` is
  always `GETGLOBAL "require"` → `LOADK "<m>"` → `CALL` (including
  `require "m"`, `require 'm'`, `require [[m]]`, `require("m")`). The
  instructions of the function and of its nested functions are walked; the
  line comes from `lineinfo`. Comments and strings cannot produce false
  positives. (LuaLS is left for `luna lsp`/`lint`/`doc`: it is another parser and
  another runtime, and here all that is needed is to know what gets loaded.)
- Name `a.b.c` → `a/b/c.lua`. Search order: the entry's directory,
  then `lib/` next to the entry. Recursive resolution, with cycles
  allowed (each module is included once).
- `@std.<n>` / `std.<n>` are checked against the linkable `@std` modules
  (none yet): `require("@std.cc")` fails at build time with a message
  explaining that it only exists inside luna.
- Modules of Lua's stdlib (`string`, `table`, `io`, `os`, `math`,
  `debug`, `coroutine`, `package`) are ignored.
- A `require` the parser cannot resolve statically (`require(name)`,
  `local r = require; r "m"`): a **warning** at build time (not an error); at runtime
  it fails if the module was not included.
- A literal module that is not found: an **error** at build time, with the list of
  paths tried and the file:line of the `require`.
- Syntax errors in any module: a build error with file:line.

### Contents of the binary

- The Lua 5.1.5 VM with every standard lib (`luaL_openlibs`).
- The bytecode of the entry and of each resolved module, registered in
  `package.preload[<name>]`, with chunkname `@<relative path>` so that
  tracebacks show project paths.
- The entry code shared with `luna run` (same C code: `arg` table, traceback,
  exit code).

### Optimization modes

| Mode | C | Bytecode | Link |
|---|---|---|---|
| `speed` (default) | `-O2`, `-ffunction-sections -fdata-sections` | keeps lines (useful tracebacks) | `--gc-sections`, `-s` |
| `size` | `-Os`, `-ffunction-sections -fdata-sections` | keeps lines | `--gc-sections`, `-s` |
| `debug` | `-O0 -g` | keeps everything | no strip |

Removing the line information from the bytecode saves little and breaks the
tracebacks, so no mode does it.

### Bytecode portability

The Lua 5.1 format fixes the endianness and the sizes of `int`, `size_t`,
`Instruction` and `lua_Number`. The three supported targets share the
host's (64-bit, little-endian), so the bytecode generated in luna works
for all of them. A target whose format differs **is rejected** at build time with a
clear message; supporting it (a dumper parameterized by target) is left for
when such a target exists.

### Runtime cache

- The runtime (VM + entry) is compiled per (target, mode) only once and
  stored as a single relocatable object (`luna ld.lld -r`).
- Location: `$LUNA_CACHE_DIR`, otherwise `$XDG_CACHE_HOME/luna`, otherwise
  `$HOME/.cache/luna`; if none is set, an error asking for
  `LUNA_CACHE_DIR`.
- Key: luna's version + hash of the runtime sources + triple + mode.
  A new luna never uses another one's objects.
- Atomic writes (temporary + rename): two parallel builds do not
  corrupt the cache.

### Runtime sources

The sources compiled per target (Lua 5.1.5, `runtime.c`) are
installed in `lib/luna/runtime/`, next to the target bundles, when luna is
built. That way a luna binary plus its `lib/` is self-contained, just like
with the bundles today.

## Technical design

### Orchestration in Lua

The pipeline (resolve, generate C, cache, invoke the compiler) is written
in **Lua** and embedded in luna as source, following the architecture:
Lua orchestrates, the backend compiles. Shorter and easier to test than in C
(`luna run` runs its unit tests).

What Lua 5.1 lacks is exposed from C in an internal module, **not**
public (`luna.internal`, not in `@std`):

- `compile(source, chunkname)` → bytecode (via `luaU_dump`) and the list of
  literal `require`s `{name, line}` + the unresolvable ones, or a syntax error
  with file:line
- `mkdir_p(path)`, `list(path)`, `stat(path)` (renaming: `os.rename`)
- `self_exe()`, `prefix()` (`luna_backend_prefix()`: the same search as the
  driver), `host_triple()`, `cpus()`, `pid()`
- `sha256(data)` for the cache keys
- `run({args...}, max)` → launches luna jobs in parallel; stops after the
  first failure and returns which one failed and its code

### Location

```
src/cmd/build/build.c         entry of `luna build`: loads and runs build/main.lua
src/core/compiler.c         luna.internal module (the native helpers above)
src/runtime/runtime.c       common entry: used by `luna run` and the binaries
src/cmd/build/*.lua             pipeline: args, targets, requires, codegen, cache
xmake.lua                   rule that embeds src/cmd/build/*.lua as source
                            and copies the runtime sources to lib/luna/runtime/
tests/build/                tests (see below)
```

`src/cmd/cmd_build.{c,h}` and `src/core/compiler.{c,h}` exist today as
empty untracked stubs; this spec fills them.

### Style

C like the rest of the repo (gnu11, header from `scripts/add_header.sh`).
Lua 5.1, modules that return a table, no globals:

```lua
local targets = {}

-- "linux/arm64" | "arm64" | "aarch64-linux-musl" -> "aarch64-unknown-linux-musl"
function targets.resolve(spec, host)
    ...
end

return targets
```

## Testing strategy

- **Unit (Lua, `luna run`)** — `tests/build/unit/*.lua`: detection of
  `require` (the four literal forms, inside nested functions,
  comments and strings that do not count, unresolvable cases), path
  resolution, target parsing, C generation.
- **Integration (shell, `env -i`)** — `tests/build/build.sh`, with a
  temporary `LUNA_CACHE_DIR`:
  - hello world compiles, runs and is static;
  - local modules in the directory and in `lib/`, nested, with a cycle;
  - `arg`, `...`, `os.exit(n)` and an error with a traceback + code ≠ 0, with
    output identical to `luna run`;
  - build errors: missing module, syntax, `@std.cc`, unknown
    target;
  - `-O speed|size|debug`; hello world < 400 KB in `speed` and in `size`;
  - the second build reuses the cache (without recompiling the runtime);
  - cross aarch64 and riscv64, run with qemu if available.
- Everything goes into `xmake smoke`; `xmake bootstrap` must stay at the fixed point.

## Commands

```
xmake                  build luna
xmake smoke            every test (including tests/build)
xmake bootstrap        self-hosting
./luna build app.lua -o app --target linux/arm64 -O size
```

## Boundaries

- **Always:** tests before every commit; builds without host
  dependencies; error messages with file:line when they exist.
- **Ask first:** adding dependencies to `scripts/deps.lock`; changing the
  format of the cache or of `lib/luna/`; exposing anything from `luna.internal` in
  `@std`.
- **Never:** run host tools; patch the fetched dependencies; leave
  partial binaries; hide an unresolved `require`.

## Success criteria

1. `luna build hello.lua && ./hello` prints the expected output in an empty
   environment, and `hello` is static.
2. A program with modules in the directory and in `lib/` behaves the same
   with `luna build` as with `luna run` (output and exit code).
3. `luna build --target linux/arm64` and `linux/rv64` produce binaries that
   run under qemu.
4. Every build error in the test list gives code ≠ 0 and a message with
   the cause and the location.
5. The second build of the same target does not recompile the runtime.
6. Hello world < 400 KB in `speed` (default) and in `size`.
7. `xmake smoke` and `xmake bootstrap` green.

## Decisions

1. Default `-O`: `speed`.
2. Global cache (`$LUNA_CACHE_DIR` → `$XDG_CACHE_HOME/luna` → `~/.cache/luna`),
   like Zig.
3. Pipeline in embedded Lua; native helpers in `luna.internal`.
4. `luna.internal` lives in `src/core/compiler.c`.

### Taken during implementation

5. **`require` detected on the bytecode**, not with regexes, a custom lexer or
   LuaLS. LuaLS is another parser and another runtime; Lua 5.1.5's already compiles
   every file and is, by definition, the one that decides what gets loaded.
6. **`luna run` looks up modules just like `luna build`**: `package.path` =
   `<entry dir>/?.lua;<dir>/lib/?.lua`, empty `cpath`. It used to use
   Lua's default `package.path` (`./?.lua`, system paths and
   `.so`), so the same program could load different modules depending on the
   mode or the current directory. In binaries both stay empty: nothing is
   looked up on disk.
7. **The generated `main.c` is data only.** Module loading and the entry
   live in `src/runtime/runtime.c`, shared with `luna run` and compiled
   once per target; that way the behavior of both modes cannot
   diverge.
8. **The cache key includes the size and mtime of the `luna` executable.** There
   is no reliable version of the embedded compiler to use instead; the
   cost is recompiling the runtime (~5 s per target and mode) after every
   rebuild of luna.
9. **`luna.*` is also preloaded in `luna run`**, to test the pipeline
   with Lua scripts. It is internal and unstable; it never goes into `@std` or into
   the binaries.
10. **The "target not installed" check lives in `runtime.object`**,
    the first step that needs the bundle (and the install prefix).
