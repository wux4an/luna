# Spec: tests that follow the change

Status: **implemented** (2026-12-05). Plan: [`tasks/test-selection.md`](../../tasks/test-selection.md). Builds on internals/specs/tests.md (the driver, suites, profiles, the shared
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

## Decisions taken while implementing

1. **Where a process records.** `LUNA_REACH=<dir>`: luna's frontend (the runtime of a built program never reads
   it) keeps a set in memory and appends it to `<dir>/reach` with one `write` at exit (`atexit`: errors and
   `os.exit` included; a process killed by a signal records nothing). Lines: `f<absolute path>` (the load trace's
   files and `@std.embed`'s reads), `m<module>` (a `require` of an embedded module), `n<module>` (a native opened),
   `e<module> <module>` (who required what).
2. **`require` is hooked, not only the loaders.** A module loaded once at start (by luna's command line) and
   required again by the test would not pass through a loader: the global `require` of every state of a recording
   process (also `async.thread`'s) is wrapped, so a test is credited with what it asks for.
3. **The command line's start is forgotten.** `luna` loads every command to build its app (`luna.cmd`), and
   that says nothing of what a test used: at the end of `src/cmd/cmd.lua` the recorded set is cleared except the
   `e` lines, and `luna.cmd.<argv[1]>` becomes the root of what runs. At resolve time a module reaches the *luna*
   modules it requires (the edges; that is how `fmt.lua` reaches `format.lua`, and `lsp`'s format reaches fmt's),
   and no `@std` module it requires only to load: that closure made `luna build`, which loads the dependency
   fetcher, reach all of `@std.http`, and every test that builds a binary with it.
4. **@std is by module.** `m@std.<x>[.…]` and `n@std.<x>[.…]` both mean the directory `src/std/<x>/`: a test that
   requires any part of a module, or opens its core, reaches all of its files, C and `deps/` included. Coarser
   than a file, and cheap to be right about.
5. **Whose reach it is.** `luna test` gives each file's process `LUNA_REACH=<dir>/<path with / as %>` (the file's
   path as given to it); what the run's own processes recorded (the driver) is `<dir>/reach`. A shell item has
   the whole run's directory, or `run_item`'s when a script holds several items (project's `init.sh`, `build.sh`).
   `@std.process` adds `LUNA_REACH` to a child's environment even with `clear_env` (the tests start luna from an
   empty one), and the suites' `env -i` is a shell function from `tests/lib/env.sh` that keeps it and `LUNA_TEST_JOBS`.
6. **Staleness is the item's sha256 and the format version** (`reach.VERSION`, 2). A new luna does not stale a map:
   the paths that changed select by themselves, and a change in C is a narrow rule. The luna's size and mtime are
   kept in the map for whoever reads it. A suite that fails drops the maps of its items; one that passes rewrites them,
   so the cost of a first run is paid once.
7. **An item without a map is selected by the old suite table** (`suites.affected`) for the changed path, not
   always: a first run in a clean tree is as wide as the old `--changed`, and the next ones are narrow. A path that
   no map, no narrow rule and no old rule selects is listed ("no test reaches it") and runs nothing; the old table's
   `quick` answer for unknown paths is gone.
8. **Items.** Test files of the suites' directories (found as `luna test` finds them) and the scripts that are tests
   of their own (`suites.LAYOUT`). `tests/std/*_test.lua` runs as a test and as a binary in one item. `cross` has no
   items: it is only run when asked for.
9. **The narrow rules** are in `tests/lib/suites.lua` (`narrow_suites` and the rules after it); the doc tests that "read
   @std's docs" are the ones whose text names `@std`'s docs (`doc @std`, `std_source`, `lib/luna/docs`, `src/std`), and
   the ones that read guides name `docs/` or `guides`: a test says it does by saying so. Those doc tests are
   minutes (the site's build alone is 400 s): they run for an @std file only when a **comment line** of it changed
   (`git diff -U0`; a new file counts), because that is where docs and examples live. A change of code alone is the
   module's tests, LuaLS's, and the checkpoint's `luna doc @std --check`.
10. **Load.** `cpus` counts `sched_getaffinity`; `luna test` runs allowed cores less one (at least 1) files at once,
    and `LUNA_TEST_JOBS` caps it (the driver sets cores less one; a person can lower it). The driver spawns the suites
    under `nice -n 10`, one after another. `luna test`'s `--help` still says "or the cores": a changed message needs six
    translations and seven docs, and the number is not what a person depends on.
11. **The site.** `scripts/lib/tour.lua` holds the inputs of the site, shared by `luna task tour`; `xmake tour` (its
    own stamp, `build/tour.stamp`, the same inputs with its own script among them) is not part of the default build;
    the test asks both stamps (`tour.current()`).
12. **`xmake smoke` follows `luna task smoke`:** without a selection, the changes decide.

## Result

Measured on a 4-core machine under `taskset -c 1-3 nice -n 10`, on a git worktree of the tree (its own driver, the
suites' maps recorded once: `std:http`, `fmt`, `lsp`, `luals`, `build`):

| Change | Chose | Time |
|---|---|---|
| `src/std/csv/csv.lua`, a line of code | `std csv_test`, `luals` | 6 s (before: no arguments meant `quick`, 15 to 18 minutes; `--changed` chose the same two) |
| `src/std/csv/csv.lua`, a comment | the same and the 6 doc tests that name @std | adds about 7 minutes (the site's build is 400 s of it) |
| `src/std/http/server.lua` | the 15 http tests, `luals`, 3 build items that fetch (`tool_test`, `prepare_test`, `build.sh`), the doc tests if a comment changed; not fmt, not lsp, not csv | http's tests 66 s |
| `src/cmd/fmt/format.lua` | `fmt_test`, `repo_test`, `lsp_test`, 4 build unit tests and `build.sh`; no other suite | |
| `docs/guides/tests.md` | 11 doc tests that read guides; nothing else | |

`luna test` under `taskset -c 1-3` runs 2 files at once; `LUNA_TEST_JOBS=1` runs one. `xmake`'s default build no
longer includes the site (`tour` is `default: false`).

Not run, by the load rules: `quick`, `all` and the bootstrap. C changed (`src/runtime/runtime.c`,
`src/core/compiler.c`, `src/std/std.c`), so the bootstrap is due.

## Decisions from the adversarial review (2026-12-06)

13. **The runner's record is kept apart.** `<run dir>/reach` (what the process that starts a suite recorded,
    `luna test` itself) reaches an item only through the runner's own code: `reach.runner_lines` drops its
    `@std` modules and natives and the files of `src/std/`, and keeps `luna.cmd.*` (the runner: `luna.cmd.test.*`,
    the `luna.cmd.lib.*` it uses) and its edges. A change of `@std.csv` selects csv's items (what each test file's
    own process loaded), not all 83 that `luna test` happened to start next to. An item whose script has no directory of its own
    (a suite's script that runs luna directly) keeps the whole record, which is its own.
14. **Narrow rules added.** A file the suites' scripts source (`tests/lib/*.sh`, `tests/<suite>/lib/*`) selects the
    items whose script, or whose suite's runner (`suites.RUNNERS`, the one list `tests/run.lua` also runs), names
    `lib/<file>`. `src/cmd/cmd.lua`, the app definition every command goes through, selects the whole quick
    profile (when in doubt, run more). A guide (`docs/<dir>/…`) selects the doc tests that name `docs/<dir>` or the
    file, no longer every test whose text says `docs/`.
15. **Where a process starts (C).** `luna_runtime_reach_reset` names the root of the reach: `luna.cmd.<command>`
    for a command, `luna.cmd.explain`/`llms`/`tour`/`inline` for `--explain[=…]`, `--llms`, `--tour`, `-e` and `-`,
    and the app itself (`luna.cmd`) for `version`, the drop-in tools' names (not modules) and other flags.
    `reach.resolve` follows the app's edges only into `luna.cmd.lib.*`: it requires every command to build its
    command line, and none of them is what `luna version` used.
16. **Changes.** `git diff --name-only --no-renames <ref>` (a rename is two paths: the old one changed too) and
    `git ls-files --others --exclude-standard` over the whole tree (what `.gitignore` ignores never counts). Without
    git, or when it fails, the driver says so and asks for a selection (`--list`) instead of failing in Lua.
17. **`--why`** prints every reason, grouped by cause under each item (`suites.why_lines`): `reach: a, b, c`,
    `narrow rule: …`. `--why=all` is the same; `--why=short` is the old line with the first two.
18. **A run that skipped tests proves less.** `luna test` prints `  - name (skipped)` under the file's line; the
    driver reads the suite's log (`suites.skipped`) and saves the map of an item that skipped, or of every item
    of the suite when a skip is outside any file section, as `#partial`. A partial map selects by what it
    reached **and** by the suite rules, so the item runs again when what the skipped tests would have
    reached changes.
19. **Paths.** `reach.resolve` takes the real path of a recorded absolute file outside the root (a checkout reached
    through a link). `suites.key` writes `%` as `%25` and `/` as `%2F` (no two paths share a key; `luna test`
    and `tests/lib/env.sh` write the same) and raises for a path with a line break. Maps of the older keys are
    ignored (the items run once and record again).
20. **`LUNA_REACH` through `clear_env`.** `@std.process` adds it to a child's environment even when the
    environment is cleared, and only when the parent has it (`env.get("LUNA_REACH")`). It is for luna's own test
    infrastructure: nothing in a program's own environment handling depends on it. AGENTS.md says so.
