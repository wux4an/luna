# Plan: `luals`, LuaLS compiled by luna

Spec: [`internals/specs/luals.md`](../../internals/specs/luals.md). Map:
[`../tools-map.md`](../tools-map.md).

## Approach

LuaLS goes through the same path as every other third-party source:
pinned in `scripts/deps.lock`, fetched by `xmake`, compiled by luna. What
is new is that the result is a program of its own, installed next to
luna, instead of objects linked into luna.

```
deps.lock [luals] ──fetch──▶ deps/luals-3.19.2/   (C/C++ + script/ meta/ locale/)
                                   │
scripts/xmake/luals.lua ──luna cc/c++ --target T──▶ build/luals/<T>/obj/*.o
                                   │ link (static, libc++), strip
                                   ▼
                  build/luals/<T>/lua-language-server
                                   │ host only: install
                                   ▼
lib/luna/tools/luals/{bin/, main.lua, script/, meta/, locale/, luna/}
                                   ▲
src/cmd/lib/luals/ (plugin, config) + @std's Lua (library)
                                   │
src/cmd/lib/luals.lua ──@std.process──▶ runs it (lint, fmt, lsp, doc)
```

## Components and order

1. **Sources** (`scripts/deps.lock`): the release's zip, as the UCD's
   and SQLite's (the fetcher already extracts zips). The zip has no
   top directory, so `root` is the archive itself.
2. **Build** (`scripts/xmake/luals.lua`, `xmake.lua`): the source list per
   OS (luamake's globs written out), flags per unit kind (C, C++, C++
   with RTTI for EmmyLuaCodeStyle), compiled with `./luna cc`/`./luna c++
   --target <triple>` in parallel (xmake's `runjobs`), each object
   rebuilt only when its source, its flags or luna changed; then link,
   strip. A phony target `luals` after `luna` for the host; a task
   `xmake luals <arch>` for the others.
3. **Install** (`lib/luna/tools/luals/`): a mirror, as `lib/luna/std/` is
   (only what changed is copied, what is left over is removed).
4. **Luna's files** (`src/cmd/lib/luals/`): `plugin.lua`
   (`ResolveRequire` for `@std.x`, `std.x` and the project's paths),
   `config.lua` (runtime version, library, plugin), the `@std` library
   (each module's Lua, by its module name) installed under `luna/`.
5. **Running it** (`src/cmd/lib/luals.lua`): find the install from luna's
   prefix, spawn with arguments, log and meta paths in luna's cache, the
   error when it is missing; `run_script` for the tools' own scripts.
6. **Tests**: suite `luals` (`tests/luals/run.sh`) and its place in
   `tests/run.sh`, `tests/README.md`, `--changed` patterns; the cross part.
7. **Docs**: AGENTS.md (layout, the companion rule, gotchas),
   internals/compiler.md (the invariant names the companion), the spec's
   status and decisions.

## Risks

| Risk | Mitigation |
|---|---|
| 96 objects × 3 targets slow every `xmake` | object cache by input; only the host's target in `xmake`; others on request |
| `-Wall -Werror` and luamake flags hide build differences | compile third-party with `-w` (AGENTS.md: their warnings are not ours), the defines luamake gives |
| Reproducibility (paths in debug info, `__FILE__` in bee.lua's errors) | `-ffile-prefix-map`, `-fdebug-compilation-dir=.`, strip; the test builds twice from two paths |
| LuaLS writes into its own tree (`meta/` generation, logs) | `--metapath` and `--logpath` always under luna's cache; the install stays read-only |
| `--check` spawns itself; qemu without binfmt cannot | cross tests run in-process scripts |
| The install grows luna's footprint | budget: under 10 MB (2.1 MB binary, 2.3 MB script, 1.7 MB meta, 0.7 MB locale) |

## Verification checkpoints

- After 2: the host binary from `xmake` answers `--version`; a second
  `xmake` compiles nothing.
- After 5: the fixture project is checked through `luna.cmd.lib.luals`
  with `@std` resolved, in `env -i`.
- End: `sh tests/run.sh all` (cross included) and `xmake bootstrap`
  (the build changed), then the docs.
