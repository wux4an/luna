# Spec: tests that follow the change

Status: **draft** (2026-12-05). Builds on internals/specs/tests.md (the driver, suites, profiles, the shared
cache). Roadmap: the item before `luna graph`.

## Objective

A change runs the tests that change can break, and nothing else, without loading the machine.

Today `tests/run.lua --changed` picks whole **suites** by hand-written path rules:
- a change in `src/cmd/` runs five suites;
- a path no rule knows runs `quick` (15 to 18 minutes);
- `luna test` uses every core, and `xmake` rebuilds the documentation site (about 3 minutes) after any
  change to an @std Lua file;
- each agent ran `quick` plus the bootstrap.

A change to `@std.http` must run http's tests and what uses http, never fmt's.

Who uses it: the user and every agent working on luna.

## Behaviour

```
luna task smoke                       the tests the working tree's changes reach (the default now)
luna task smoke -- --changed <ref>    the same, against a git ref (a branch, HEAD~3)
luna task smoke -- --why              print each chosen test and the changed path that chose it, run nothing
luna task smoke -- quick | all        the profiles, as before: only when asked for
luna task smoke -- <suite[:items]>    as before
```

### What a change reaches: the reach map

Every test item records its **reach**: the repository files the luna processes under it used.

- **Items.** An item is a test file run by `luna test`, or a shell script of a suite.
- **What is recorded.**
  - Files loaded from disk: the existing load trace (`LUNA_TRACE`), and @std.embed reads.
  - Embedded Lua modules required: `luna.cmd.*`, @std's Lua and the catalogs. Each is mapped back to
    its source file through the embedded table's paths.
  - Native @std modules opened. Each is mapped to its `src/std/<m>/` C files and `deps/`.
  - The same for every luna child process: the variable that carries the recording (`LUNA_REACH`, a
    directory) is passed on to children, unlike `LUNA_TRACE`.
- **Storage.** The map is kept per item in `build/tests/reach/`, together with what it was recorded
  with (the item's own sha256, and luna's build id). A normal run records as it goes, cheaply: one
  append per process.
- **Selection.** A changed path selects the items whose reach holds it.
- **Rules for what no trace sees.** These are kept, much narrower than today:
  - a test file selects itself;
  - a fixture directory selects the tests that read it;
  - `xmake.lua`, `build.lua`, `scripts/**` select the build suite's items;
  - the backend's C selects compiler/tools;
  - luna's own C (`src/runtime`, `src/core`, `src/cmd/*.c`) selects the items that ran the code paths
    it holds, by a rule per file;
  - `docs/**` selects the doc tests that read guides;
  - the i18n catalogs select `i18n_test`.
- **Fallbacks.**
  - An item with no map, or a map recorded from an older version of the item, runs (and records).
  - A path with neither a reach nor a rule falls back to the old suite rules, never to `quick`, and
    `--why` says so.

### Running only what was chosen

- A suite runs only its chosen items: `luna test <the chosen files>`, and only the chosen shell scripts.
  `std` runs only the chosen modules, as a test and as a binary.
- Suites run one after another. Inside each, `luna test` runs files in parallel.

### A machine that stays usable

- **`luna test`'s default `-j`** is the cores luna is allowed to use (`sched_getaffinity`, so
  `taskset` counts) minus one, at least 1. It runs children at a lower priority when started by the
  test driver (`nice`). `LUNA_TEST_JOBS` caps it for the driver.
- **`xmake` no longer builds the documentation site.**
  - `xmake tour`, `luna task tour` and `luna task all` build it; the release and `luna --tour`'s users
    run those.
  - A test that needs the site checks it is current (its stamp) and is skipped with the reason "run
    `xmake tour`" when it is not.
  - `luna task check` builds it.
- **The bootstrap and `quick`** are for the end of a feature, when C or the build changed. AGENTS.md
  says so in the commands table, and `luna task smoke` with no argument never runs them.

## Project structure

```
tests/lib/suites.lua     selection: reach maps + the narrow rules + fallbacks (pure, unit-tested)
tests/lib/reach.lua      reading and writing build/tests/reach/
tests/run.lua            --changed default, --why, chosen items per suite, LUNA_TEST_JOBS
src/runtime/runtime.c    LUNA_REACH: record embedded modules, natives, disk files; pass it to children
src/core/compiler.c      cpus from sched_getaffinity
src/cmd/test/test.lua    default -j = allowed cores - 1
xmake.lua, scripts/xmake/tour.lua   the tour out of the default build
tests/*/run.sh           accept a list of files/items
```

## Testing strategy

- **Unit tests of the selection.**
  - Reach maps decide, and narrow rules apply only where no map exists.
  - A stale map means a rerun, and an unknown path falls back to the old rules (never `quick`).
  - `--why` explains each choice.
- **Recording.**
  - An item that runs `luna fmt` as a child records fmt's modules.
  - A test requiring `@std.http` records `src/std/http/*`.
  - A native module records its C.
- **End to end on luna's tree** (git worktree in a temporary directory):
  - touching `src/std/http/server.lua` selects http's tests (and the doc tests that read @std's docs),
    not fmt's;
  - touching `src/cmd/fmt/format.lua` selects fmt's and lsp's formatting tests;
  - touching a guide selects only doc tests.
- **Load.**
  - `luna test` under `taskset -c 1-3` uses 2 jobs.
  - `xmake` after an @std Lua change no longer builds the tour.

## Boundaries

- Always:
  - when in doubt, run more, never less: a missing or stale map runs the item;
  - selection is explainable (`--why`).
- Ask first: dropping a suite from `quick`; changing what `luna task check` runs.
- Never: a test chosen by timing or flakiness; skipping a failing test to save time.
