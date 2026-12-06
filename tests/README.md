# Tests

Every test runs luna with an **empty environment** (`env -i`, no `PATH`):
it proves luna uses nothing from the host. `tests/run.lua` is the driver (Lua,
with its pure part in `tests/lib/suites.lua`); `luna task smoke`, `xmake smoke`
and `just` call it.

```
tests/
├── run.lua           the driver: suites, selection, times, summary
├── lib/suites.lua    its selection: what a change reaches (unit-tested)
├── lib/reach.lua     the reach maps of build/tests/reach/ (what each test used when it last ran)
├── lib/env.sh        sourced by every suite's script: `env -i` that keeps LUNA_REACH, items of a script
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
├── graph/            luna graph: model, layout, views, end to end (spec luna-graph.md)  → suite graph
│   ├── unit/           model, sizes, layout invariants, snapshots of the views
│   └── fixtures/       plain (a project), cycles, noentry
└── std/              one file per @std module                       → suites std, cross
    ├── <module>_test.lua      run with luna test, then as binaries
    ├── <module>_data/         its fixtures (embed_data/, crypto_data/…)
    ├── run.sh                 luna test + linux/amd64 binaries
    └── binaries.sh            every file as a binary, per target
```

## Choosing what to run

**`luna task smoke` with no arguments runs the tests the working tree's changes reach**, and
nothing else (spec: internals/specs/test-selection.md). `quick`, `all` and the bootstrap are for the
end of a feature that touched C or the build, and for checkpoints: they run for 15 minutes or more.

| Command | Runs | Typical time |
|---|---|---|
| `luna task smoke` / `just test` | the tests the changes since `HEAD` (staged or not, and new files in tests/ and src/) reach | seconds to a few minutes |
| `luna task smoke -- --why` / `just why` | prints each chosen test and the path that chose it; runs nothing | instant |
| `luna task smoke -- --changed main` | the same, against a git ref | |
| `just std yaml html` | those @std modules: `luna test` + amd64 binaries | seconds |
| `just file tests/std/yaml_test.lua` | one file with `luna test`, nothing else | < 1 s |
| `just test build project` | whole suites | 1–2 min each |
| `just cross yaml` | those modules as arm64 and rv64 binaries (qemu) | seconds per module |
| `just quick`, `just test-all` / `xmake smoke all` | `quick` (every suite but cross), every suite | 15+ min |
| `just check` | the site, every suite, then `xmake bootstrap` | checkpoints |

Without `just`: `luna task smoke -- [selection]` (or `luna run tests/run.lua
[selection]`; `--list` shows the suites, `-n` prints what would run, `-v`
streams the output). The suites run one after another, niced; inside each,
`luna test` runs files in parallel on the cores it may use (what `taskset`
allows) less one, at most `LUNA_TEST_JOBS`.

## How the changes choose the tests

An **item** is a test file (run by `luna test`) or a shell script of a suite
(`tests/build/build.sh`, `tests/project/init.sh`, `tests/run/run.sh`…). Every
item has a **reach map** in `build/tests/reach/<path with / as %>.txt`: the
repository files its processes used the last time it passed, recorded by luna
itself while the suite ran (`LUNA_REACH`: the files it loaded from disk, the
embedded modules it was asked to `require` and the luna modules those need, the
native ones it opened; an @std module counts as the directory `src/std/<m>/`).
A map says which version of the item it describes (sha256): another version, no
map, or a failed run means the item has none.

For each changed path, in this order:

1. a test file or script selects itself; a module's `<m>_data/` and `<m>_cases.lua` select its tests;
2. the items whose map holds the path (a directory entry holds what is under it) are selected;
3. a file under `tests/<dir>/` that no map holds (a fixture read through `@std.fs`, a runner)
   selects the tests of the directory that name it, else all of them;
4. what no trace sees, by narrow rules (`narrow_suites` and its neighbours in tests/lib/suites.lua):
   `xmake.lua`, `build.lua`, `scripts/**` select the build suite; `src/backend/`, the compiler suites;
   luna's own C (`src/runtime`, `src/core`, `src/cmd/*.c`, `src/luals`) and the `@std` registry, the suites
   that run it; an `@std` Lua file, LuaLS's items and, when a comment of it changed, the doc tests that
   name @std; `docs/**`, the doc tests that read guides; `src/i18n/`, `i18n_test`;
5. an item without a map runs when the old suite table (`suites.affected`) says its suite can be affected;
6. a path nothing selected falls back to that table's suites; one that table does not know either is
   reported ("no test reaches it") and never becomes `quick`.

`--why` prints all of it. After a run the maps of the items that passed are rewritten, so the first
run after a fresh checkout (or a long time) is wider and the next ones are narrow. A suite run whole
(`just test lint`) records its items too.

Cross binaries are never chosen by the changes: add `cross:<module>`
for native code, and run `just check` at checkpoints.

The tests that read `lib/luna/docs` (the documentation site) need `xmake tour` (or
`luna task tour`): `xmake` leaves it out, and they are skipped, saying so, while it is not current.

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
- A new test file under a suite's directory is an item at once. A new script of a suite: source
  `tests/lib/env.sh` after `luna=` (its `env -i` carries `LUNA_REACH`), take the items asked for from
  its arguments (`tests_in`, `wanted`, `run_item`), and add it to `suites.LAYOUT` in tests/lib/suites.lua.
- A shell suite prints `ok    <name>` / `FAIL  <name>` lines and exits
  non-zero on a failure: the driver shows the `FAIL` and `✗` lines and
  keeps the full output in `build/tests/logs/<suite>.log`.
- Fixtures that fail on purpose never match `*_test.lua`/`test_*.lua`.
