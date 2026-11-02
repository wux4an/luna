# Spec: standard library (`@std`)

Status: **implemented**. Plan and tasks: `tasks/archive/std/`.

## Capability map

| id | Responsibility | Depends on | Spec |
|---|---|---|---|
| `std-core` | Module layout, registration in `luna run`, `std.x` alias, Lua and native modules in `luna build` | — | this one |
| `std-test` | `@std.test` (pure Lua) | std-core | [`luna-test.md`](luna-test.md) |
| `luna-test` | `luna test` command | std-test | [`luna-test.md`](luna-test.md) |
| `std-json` | `@std.json` (native, cJSON) | std-core | [`std-json.md`](std-json.md) |
| `std-embed` | `@std.embed` (native, Go-style embedding) | std-core | [`std-embed.md`](std-embed.md) |

Order: std-core in `luna run` → std-test → luna-test → std-json → std-core
in `luna build` (Lua modules, then native ones). The rest of the modules
(AGENTS.md, "Standard library") follow this same layout, each with its own
spec.

## Objective (std-core)

A program uses `require("@std.<name>")` (or its alias
`require("std.<name>")`) and it works **the same** in `luna run` and in the
`luna build` binary, without the binary loading anything from disk. A binary
only carries the modules the program uses: hello world does not grow.

User: someone who writes a Lua program with Luna and expects a ready
standard library, without a package manager.

## Scope

**In:**
- The layout of a module and how it gets into luna.
- `luna run`: every module available, Lua and native.
- `luna build`: Lua `@std` modules as bytecode; native modules
  compiled per (target, mode, module), cached and linked only if
  used.
- `std.<name>` → `@std.<name>` alias in both modes, with the same table.

**Out:**
- Mixed modules (Lua + native): added when a module needs them.
- Resolution of `@std` in LuaLS (`luna lsp`): it has its own spec.
- `@std.embed`: it has its own spec ([`std-embed.md`](std-embed.md)).

## Behavior

- `require("@std.x")` and `require("std.x")` return the **same** table
  (the alias is a loader that does `require("@std.x")`).
- An unknown `@std` is a `luna build` error with file and line,
  as today.
- `@std.cc` is still luna-only: `luna build` rejects it with the
  current message.
- A binary that does not use `@std` is identical to before (same size).
- A binary that uses a native module carries only that module and its
  dependencies: `luna nm` shows no symbols from other modules.

## Technical design

### Layout

```
src/std/std.c              registry: {name, luaopen} table of the natives + preload
src/std/<name>/<name>.lua  Lua module: code + LuaLS annotations
                           native module: `---@meta` stub (annotations only)
src/std/<name>/native.c    natives only: exports luaopen_std_<name>
src/std/<name>/deps/<lib>/ C of the module, fetched unchanged (scripts/deps.lock)
```

A module is native if it has a `native.c`. `@std.cc` moves from `src/std/cc.c`
to `src/std/cc/`.

### `luna run`

- The `native.c` files and their `deps/` are compiled into luna; `std.c`
  registers them in `package.preload["@std.<name>"]`.
- Lua modules are embedded with `scripts/xmake/embed_lua.lua` (the same
  generator as `luna.build.*`, generalized to a list of name/file)
  and preloaded as `@std.<name>`, with chunkname `@std/<name>.lua`.
- The runtime (`src/runtime/runtime.c`) adds the alias after the
  preload, in both modes: for each `@std.X` in `package.preload`,
  `std.X`.

### `luna build`

- `resolve` normalizes `std.X` → `@std.X` and registers it only once.
- **Lua module:** the source comes from the copy embedded in luna
  (`luna.internal`), is compiled to bytecode and goes into the binary's
  module table like any other. A single source of truth.
- **Native module:** xmake installs `native.c` + `deps/` in
  `lib/luna/std/<name>/`. It is compiled with the same mechanism as the runtime
  (a relocatable object per (target, mode), cached atomically); the key
  includes the module's sources. `codegen` declares the `luaopen_std_*`
  used and passes them to `luna_runtime_bundle_main`, which preloads them.

## Testing strategy

- `tests/run/`: alias (`require("std.cc") == require("@std.cc")`).
- `tests/build/build.sh`: a binary with a Lua `@std` module and with a
  native one (also cross under qemu); `luna nm` confirms that hello carries
  no symbols of native modules and the json app does; hello does not change size;
  the second build uses the cache.
- Unit tests of `resolve`, `codegen` and `runtime` (`tests/build/unit/`).

## Boundaries

- **Always:** modules are registered in `package.preload`; nothing is
  looked up on disk in a binary.
- **Ask first:** a new C dependency for a module.
- **Never:** edit `deps/` (it is replaced from upstream); link an
  unused native module.

## Success criteria

1. `@std.x` and `std.x` give the same table in `luna run` and in binaries.
2. A binary with `@std.json` runs on x86_64, aarch64 and riscv64.
3. A binary only carries the modules it uses (hello world adds none).
4. `xmake smoke` and `xmake bootstrap` green.

## Decisions

1. A module is Lua or native, not mixed (for now). *Superseded: mixed
   modules exist since internals/specs/std-conventions.md.*
2. The Lua source of `@std` lives embedded in luna; `lib/luna/std/` only
   has C sources.
3. The alias is a loader that delegates to `require("@std.x")`, not a second
   copy of the module.

### Taken during implementation

4. **Hello world grows 576 bytes, once**: the alias registration lives
   in the common runtime (`src/runtime/runtime.c`), in both modes. "Does not
   grow" in the criteria means that no module the program does not use
   gets in.
5. `@std.*` and `luna.*` share the table of embedded sources
   (`src/core/embedded.h`), sorted by name; each preload registers
   only its own prefix. Chunkname of a Lua `@std` module: `@std/<name>.lua`.
6. The `luaopen_std_*` of the natives are declared in `src/std/std.h`.
7. **`lib/luna/std/` carries every native module, `cc` too**: xmake does not
   repeat the list of luna-only modules (it lives in `resolve.lua`, which rejects
   `@std.cc`). It also carries `std.h`; the modules compile with
   `-I lib/luna -I lib/luna/runtime`.
8. **The runtime cache was generalized** to "C directory → relocatable
   object": `<cache>/<name>/<key>/<name>.o`, with `runtime` and
   `std-<module>` as names. A module's key includes its sources,
   `std.h` and the Lua headers.
9. The natives table of the generated `main.c` exists even when empty:
   hello grows 128 more bytes. Total compared with before `@std`: 704 bytes
   (262296 with `-O speed`). `@std.json` adds ~15 KB; `@std.test`, ~10 KB.
