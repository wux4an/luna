# Spec: `luals`, LuaLS compiled by luna

Status: **implemented** (2026-10-19). Plan and tasks: `tasks/archive/luals/`. Map:
[`tasks/tools-map.md`](../../tasks/tools-map.md) (id `luals`).

## Objective

`luna lint`, `fmt`, `lsp` and `doc` stand on LuaLS (lua-language-server).
This module makes LuaLS part of luna: compiled by luna's own compiler from
pinned sources, for every target luna has, installed with luna and run
only by luna. A user installs nothing; a new target for luna is a new
target for the tools.

## Facts it builds on (checked 2026-10-19)

- LuaLS 3.19.2's release has its sources with every submodule in one
  archive (`lua-language-server-3.19.2-submodules.zip`, 32 MB, sha256
  `819ecf3bba08c1e6ea182c78d0236990004d47651cc5165aaafc879cb0d71444`).
- Its native part is 96 C/C++ files: Lua 5.5 (`onelua.c`), bee.lua
  (files, threads, processes, sockets, file watching; one file per OS for
  each), lpeglabel, EmmyLuaCodeStyle (its formatter, `code_format`, which
  needs RTTI) and `make/modules.cpp`. Its build tool, luamake, lists them
  by globs per OS.
- With `luna cc`/`luna c++` (`-std=c11`/`-std=c++17 -O2`, static, libc++)
  all 96 compile and link for x86_64, aarch64 and riscv64 (about 2 min
  each on 4 cores). The x86_64 binary checks luna's `src/` in 22 s; the
  aarch64 one runs `--check` under qemu, and the riscv64 one runs a script
  that formats with `code_format`. Stripped, the binary is 2.1 MB.
- `--check` spawns workers of itself (`bee.subprocess`): under qemu that
  works only where the host has binfmt for the architecture (this
  machine has it for aarch64, not riscv64).
- The binary runs `bin/main.lua` (LuaLS's bootstrap), which takes the
  install's root from the executable's path; given a script path as its
  first argument it runs that script instead of the server, with bee.lua,
  lpeglabel and `code_format` available.
- bee.lua's CI builds Linux, Windows (MSVC, clang-cl, MinGW), macOS and
  FreeBSD/OpenBSD/NetBSD: the targets luna plans are covered upstream.

## Behavior

### Sources

- `scripts/deps.lock` pins the archive (`[luals]`), installed into
  `deps/luals-3.19.2/` (gitignored, as Lua 5.1 is): the native sources
  and LuaLS's `script/`, `meta/` (without `meta/3rd/`, the definitions of
  other frameworks: 4.8 MB) and `locale/`.
- Updating LuaLS is a new version, URL and sha256 in the lock, and the
  source list checked again (decision 2).

### Build

- The source list and flags of luamake are written once, in
  `scripts/xmake/luals.lua` (per OS, as luamake has them): the build
  compiles them with **`luna cc`/`luna c++ --target <triple>`**, the
  same compiler and target bundles as `luna build`, never the host's
  compiler and never xmake's toolchain for this target.
- `xmake` builds it for the host, after `./luna`, and installs it;
  `xmake luals <arch>` builds it for another target into
  `build/luals/<triple>/` (as `xmake bundle <arch>` does for bundles).
  Objects are cached: a no-op `xmake` compiles nothing.
- Reproducible: `-ffile-prefix-map` and `-fdebug-compilation-dir=.` as
  `luna build`, stripped: the same sources give the same bytes from any
  path.

### Install

```
lib/luna/tools/luals/
  bin/lua-language-server     the binary (host's target)
  bin/main.lua                LuaLS's bootstrap
  main.lua, script/, meta/, locale/    LuaLS's Lua (unchanged)
  luna/                       Luna's own files (below)
```

- `luna/library/@std/`: the `@std` modules' annotated Lua (the `---@meta`
  stubs, the Lua modules, their submodules and internal parts), so LuaLS
  knows every `@std` function; `require("@std.x")` resolves there by
  LuaLS's own `?.lua` rule.
- `luna/plugin.lua` (from `src/luals/plugin.lua`, not embedded in luna:
  it runs inside LuaLS): its `ResolveRequire` maps `std.x` to the same
  file. A project's modules resolve by LuaLS's default rules, as
  `luna run` finds them (checked by the suite).
- Scripts the other tools run inside the binary (`fmt.lua`, the lint
  driver) live in `luna/` too.

### Running it

- `luna.cmd.lib.luals` finds the install from luna's prefix (the same
  walk as `lib/luna/`) and spawns it with `@std.process` (arguments,
  never a shell, a timeout of 600 s). `luals.settings` are luna's
  settings, written per run into a config file of the run's own
  directory: Lua 5.1, `@std` as the library, the plugin, and modules
  found only where `luna run` finds them (`runtime.path` relative to the
  checked directory, `?.lua` and `lib/?.lua` by default, a project's
  entry directory given by the caller; `runtime.pathStrict`), so a
  project needs no `.luarc.json`.
- `luals.check(path)` checks a directory, or a file with its directory's
  modules, at every level (Hint included), and returns the diagnostics
  sorted; a report that cannot be read is an error, never a clean
  result. Logs go to a fresh directory of luna's cache, the meta to one
  per LuaLS version (`<cache>/luals/meta-<version>`).
- LuaLS writes a debug copy of what it generates to
  `<install>/log/middleScript.lua` whatever `--logpath` says
  (`script/library.lua`); it fails silently on a read-only install, so it
  is left alone.
- A missing install is the error `luna <command>: LuaLS is not installed
  in <prefix>/lib/luna/tools/luals (build luna with xmake)`.
- The tests run it with an empty environment (`env -i`): it reads
  nothing from the host either.

## Commands

```
xmake                      # luna, then LuaLS for the host, installed
xmake luals aarch64        # LuaLS for another target, build/luals/<triple>/
sh tests/run.sh luals      # the new suite
```

## Project structure

```
scripts/xmake/luals.lua      the source list and the build (luna cc/c++)
src/cmd/lib/luals.lua        finding and spawning it
src/luals/                   Luna's files installed into luna/ (plugin, the tools' scripts)
tests/luals/run.sh           the suite: build, run, cross under qemu
tests/luals/fixtures/        small projects: @std requires, a type error
```

## Testing strategy

- `tests/luals/run.sh` (suite `luals`): the installed binary answers
  `--version`; `--check` on a fixture that requires `@std.fs` reports no
  undefined module and does report a planted type error; a script run
  inside it gets `code_format`.
- The same suite runs the aarch64 and riscv64 builds (`xmake luals
  <arch>`) under qemu when they and qemu are there: a script inside each
  drives every native part (code_format, bee.lua, lpeglabel), since
  `--check` spawns itself and qemu without binfmt cannot follow; LuaLS's
  Lua is the same on every target.
- Reproducibility: two builds from scratch give the same bytes (checked
  by hand); from another path the bytes rely on `-ffile-prefix-map`, as
  luna build's do (tests/project/build.sh checks that one). A build per
  path in the suite would take minutes: a trade-off, written down here.

## Boundaries

- **Always:** compile with luna's compiler and the target's bundle; keep
  the source list in one file; run it only through
  `luna.cmd.lib.luals`.
- **Ask first:** a LuaLS update; adding files to `meta/` or keeping
  `meta/3rd/`; any change to LuaLS's own files (there should be none).
- **Never:** download a prebuilt binary; compile it with the host's
  compiler; run a LuaLS found on the host's `PATH`; edit LuaLS's files.

## Success criteria

1. `xmake` on a clean tree installs `lib/luna/tools/luals/` and a no-op
   `xmake` compiles nothing.
2. `xmake luals aarch64` and `xmake luals riscv64` produce binaries that
   pass the cross checks under qemu.
3. `require("@std.fs")` in a fixture resolves: no `undefined` report,
   and `fs.read`'s parameters and returns are known.
4. Two builds from different directories are byte-identical.
5. The install (binary + Lua) is under 10 MB.

## Open questions

1. **Where Luna's own diagnostics go** (for `luna-lint`): LuaLS's
   plugins cannot add diagnostics, but `proto.diagnostic.register` is a
   plain function and diagnostics are found by name
   (`core.diagnostics.<name>`), so a driver script can register ours from
   files of our own before checking. To confirm in lint's spec.


## Decisions

1. LuaLS only, compiled by luna; StyLua out (Rust); no prebuilt
   binaries (the user, 2026-10-19).
2. luamake is not used: its file lists are reproduced in
   `scripts/xmake/luals.lua`, as the LLVM tools' lists are in
   `scripts/gen0/build.sh`.
3. EmmyLuaCodeStyle is compiled with RTTI (it uses `dynamic_cast`);
   the rest as luamake builds it (`rtti = "off"`).
4. Every language of `locale/` is installed (708 KB): LuaLS picks the
   user's (the user, 2026-10-19).
17. **One temporary directory per LuaLS on Windows (2026-12-10).** bee.lua's channels on Windows are socket pairs found through
    `<TEMP>\bee1.tmp` (`GetTempFileNameW` with a fixed number), so LuaLS processes that start together read each other's
    port: "Duplicate channel 'task:N'" or an endless wait. luna starts each LuaLS with `TEMP` and `TMP` set to its own `run`
    directory (`luna.cmd.lib.luals`, `own_temp`). Details and evidence: luna-lsp.md, decision 17.
18. **luna corrects LuaLS from inside it (2026-12-10).** What LuaLS does wrong and luna must not wait for is fixed by
    `src/luals/fixes.lua`, which luna's plugin applies to the modules LuaLS has loaded (never by editing LuaLS's files): each fix
    checks that what it changes exists, is applied once per process and says in LuaLS's log whether it was. The first:
    a newer change of a document whose diagnosis an older, stale diagnosis closed (luna-lsp.md, decision 18).
