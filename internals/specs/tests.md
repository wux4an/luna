# Spec: the test system

Status: **implemented**. Plan: [`tasks/test-system.md`](../../tasks/test-system.md).
Superseded in part by [`test-selection.md`](test-selection.md): the default of the driver is now the tests the
changes reach (the reach maps), not `quick`; `--changed`'s path table below is what that spec falls back to.

## Objective

Choose what to test. A change to one @std module should be checked in
seconds, not by the whole suite (about 12 minutes, and 25 with
`xmake bootstrap`, which ran everything again with gen 3). The full run
stays one command for checkpoints.

## Where the time went (before)

| Suite | Time |
|---|---|
| @std (`luna test`, then every file as a binary on 3 targets) | 559 s |
| project | 77 s |
| build (unit 16 s, integration 48 s) | 64 s |
| compiler, tools, luna run, luna test, watch | 60 s |

The @std binaries were built with a new, empty cache each run: the
runtime and every native module (lexbor, TF-PSA-Crypto, libyaml…) were
compiled again for three targets every time.

## Design

Ideas taken from established runners: LLVM's lit (select tests by path),
cargo-nextest (filtersets, profiles), Zig's test steps (suites by kind),
and affected-test selection in monorepos (map changed paths to tests).

- **Suites** with names: `compiler tools run test watch build project std
  cross`. `std` and `cross` take items: `std:yaml,html`.
- **Profiles**: `quick` (every suite but `cross`, the default) and `all`.
- **`--changed [ref]`**: the suites affected by the changed files, from a
  table of path patterns (tests/README.md).
- **One driver**, `tests/run.sh` (POSIX sh, no host tools beyond the
  ones the suites already use): each suite's time, a summary, the
  output in `build/tests/logs/<suite>.log` and only failures on screen
  (`-v` streams everything, `-n` prints the plan).
- **A shared build cache** for the tests, `build/tests/cache/`.
- **Front doors**: a `Justfile` (groups `build`, `test`, `check`) and
  `xmake smoke [selection]`. `just` is optional.

## Decisions

1. The cache is shared because its keys already make it safe: luna's
   size and mtime, the target, the mode and every source. Tests about
   the cache or reproducibility keep their own empty caches.
2. `xmake bootstrap` runs the `quick` profile with gen 3: the cross
   binaries are left to `all` (the compiler suite still builds and runs
   cross programs with gen 3).
3. `--changed` never selects `cross` (qemu is slow); it counts new files
   only under `tests/` and `src/`, so unrelated untracked files in a
   working tree do not trigger a full run. An unknown path used to select
   `quick`; since test-selection.md it is reported and selects nothing.
4. `tests/lua/` became `tests/run/`: suites are named after what they
   test (`luna run`), like `test/`, `watch/`, `build/` and `project/`.
5. The Justfile only calls xmake and tests/run.sh: nothing is defined
   twice.
6. `binaries.sh` runs its targets side by side (each target's output is
   kept and printed in order): qemu is the slow part.

## Result

With a warm cache: one module (`just std yaml`) about 1–2 s; `quick`
about 3.5 min; `all` about 6.5 min (cross 3 min, from 4.3 sequential);
`xmake bootstrap` builds gen 2 and 3, then runs `quick` with gen 3 (about
5 min: gen 3 is a new luna, so its cache entries are new). Before: 12.5
min for `xmake smoke` and about 25 min with `xmake bootstrap`.

## Success criteria

1. `just std <module>` runs one module's tests and binaries in seconds
   with a warm cache.
2. `xmake smoke` (all suites) and `xmake bootstrap` stay green.
