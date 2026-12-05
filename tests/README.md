# Tests

Every test runs luna with an **empty environment** (`env -i`, no `PATH`):
it proves luna uses nothing from the host. `tests/run.lua` is the driver (Lua,
with its pure part in `tests/lib/suites.lua`); `luna task smoke`, `xmake smoke`
and `just` call it.

```
tests/
├── run.lua           the driver: suites, selection, times, summary
├── lib/suites.lua    its selection and the changed-path map (unit-tested)
├── README.md         this file
├── compiler/         luna cc / c++ and the drop-in tools
│   ├── smoke.sh        C, C++, assembly, multi-file, cross + qemu   → suite compiler
│   ├── tools.sh        ar, objcopy, strip…, compiler-rt, --help     → suite tools
│   └── src/            the programs they compile
├── run/              luna run, std.x alias, @std.test output, @std.cc → suite run
├── test/             luna test (fixtures that fail on purpose)      → suite test
├── watch/            luna run --watch, luna test --watch            → suite watch
├── build/            luna build                                     → suite build
│   ├── unit/           the pipeline's modules, with @std.test
│   ├── script/         build.lua end to end: the real binary, temporary projects (shared cache)
│   ├── build.sh        integration: binaries, cache, @std, embed
│   └── fixtures/
├── project/          Luna.toml, luna init, luna task, project builds           → suite project
│   ├── unit/  init.sh  build.sh (reproducibility)  fixtures/
├── deps/             luna add, Luna.lock, dependencies (git) in run/test/build → suite deps
│   ├── unit/ (pure parts)  lib/ (the local servers playing github.com)  e2e.sh
├── lint/             error codes, luna --explain, luna lint            → suite lint
├── fmt/              luna fmt                                          → suite fmt
├── lsp/              luna lsp, through an LSP client (lib/client.lua)  → suite lsp
├── doc/              luna doc: the model (snapshots), outputs, doctests,
│                     translated guides (fixtures/translated)       → suite doc
├── repl/             luna -e, luna - and the REPL (spec luna-repl.md)  → suite repl
├── bridge/           luna bridge: wire, host, SDK, packages, bundle (spec luna-bridge.md)  → suite bridge
│   └── inline_test.lua  code without a file: output, arg, exit codes, chunk names, modules
├── luals/            LuaLS as luna compiles and installs it          → suite luals
│   ├── luals_test.lua  version, --check, its formatter, no host paths
│   └── fixtures/
└── std/              one file per @std module                       → suites std, cross
    ├── <module>_test.lua      run with luna test, then as binaries
    ├── <module>_data/         its fixtures (embed_data/, crypto_data/…)
    ├── run.sh                 luna test + linux/amd64 binaries
    └── binaries.sh            every file as a binary, per target
```

## Choosing what to run

| Command | Runs | Typical time |
|---|---|---|
| `just std yaml html` | those @std modules: `luna test` + amd64 binaries | seconds |
| `just file tests/std/yaml_test.lua` | one file with `luna test`, nothing else | < 1 s |
| `just test-changed` | the suites the current changes affect | depends |
| `just test build project` | whole suites | 1–2 min |
| `just test` | the `quick` profile: every suite but cross | ~3.5 min |
| `just cross yaml` | those modules as arm64 and rv64 binaries (qemu) | seconds per module |
| `just test-all` / `xmake smoke` | every suite | ~6.5 min |
| `just check` | every suite, then `xmake bootstrap` (gen 3 runs `quick`) | checkpoints |

Times are with a warm build cache (see below); the first run after
rebuilding luna compiles the runtime and native modules once per target.

Without `just`: `luna task smoke -- [selection]` (or `luna run tests/run.lua
[selection]`; `--list` shows the suites, `-n` prints what would run, `-v`
streams the output).

**Day to day:** `just std <module>` or `just file …` while working on a
module; `just test-changed` before a commit; `just check` at checkpoints
and before pushing.

## How `--changed` maps files to suites

| Changed | Suites |
|---|---|
| `src/std/<m>/…`, `tests/std/<m>_test.lua`, `tests/std/<m>_data/…` | `std:<m>` |
| `src/std/std.{c,h}`, `errors.h`, `int64.h`, `tests/std/*.sh` | `std` |
| `src/runtime/`, `src/core/`, `src/cmd/build/` | run, build, project, std |
| `src/cmd/`, `src/cmd/main.c` | tools, run, test, build, project |
| `src/cmd/test/` | test, watch |
| `src/cmd/run/` | run, watch |
| `src/project/` | project |
| `src/backend/`, `scripts/gen0/`, `scripts/alpine.lock`, `tests/compiler/` | compiler, tools |
| `src/cmd/diagnostics/`, `src/cmd/explain/` | build, lint |
| `src/cmd/fmt/` | build, fmt, lsp |
| `src/cmd/lsp/` | build, lsp |
| `src/cmd/doc/` | build, doc |
| `src/cmd/repl/` | build, repl |
| `src/cmd/bridge/` | build, bridge |
| `src/cmd/main.c`, `src/cmd/run/run.c`, `src/cmd/inline/` | tools, run, test, build, project, repl |
| `scripts/xmake/luals.lua` | luals |
| `tests/<suite>/…` | that suite |
| `docs/`, `tasks/`, `*.md` | nothing |
| anything else (`xmake.lua`, `scripts/deps.lock`, the driver…) | quick |

Cross binaries are never chosen by `--changed`: add `cross:<module>`
for native code, and run `just check` at checkpoints.

## The build cache

`luna build` caches the runtime and the native @std objects per target and
mode. The tests share one cache, `build/tests/cache/` (`LUNA_TEST_CACHE`
changes it): its keys include luna's size and mtime and every source, so
it is never stale, and the second run of the std suite takes seconds
instead of minutes. Tests that check the cache itself or reproducibility
(`tests/build/build.sh`, the copies in `tests/project/build.sh`) keep
their own empty caches on purpose. `just clean-tests` deletes it.

## Writing tests

- An @std module: `tests/std/<module>_test.lua` (and `<module>_*_test.lua`
  for more files), with `@std.test`. It also runs as a built binary on
  every target: use only `@std` and the Lua stdlib, never `luna.*`. A file
  that can only run under `luna run` starts with
  `-- binaries.sh: skip (<reason>)`. Fixtures go in `tests/std/<module>_data/`.
- Test data fetched from upstream (html5lib, the YAML test suite…) is
  pinned in `scripts/deps.lock` and lands in `build/testdata/`; tests run
  from the repository root.
- A shell suite prints `ok    <name>` / `FAIL  <name>` lines and exits
  non-zero on a failure: the driver shows the `FAIL` and `✗` lines and
  keeps the full output in `build/tests/logs/<suite>.log`.
- Fixtures that fail on purpose never match `*_test.lua`/`test_*.lua`.
