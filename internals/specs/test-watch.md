# Spec: `luna test --watch`

Status: **implemented**. Plan and tasks: `tasks/archive/watch/`. Map: [`watch.md`](watch.md) (id `test-watch`, depends
on `fs-watch`, `load-trace`, `test-robust`).

## Objective

Keep the tests running while you work: the first run is the whole suite;
after that, saving a file re-runs exactly the test files that depend on
it, with the same output and summary as a normal run.

## Command

```
luna test --watch [--clear] [paths…] [--filter p] [-j N] [--timeout S]
```

Every option of `luna test` keeps its meaning for each run.

## Behavior

```console
$ luna test --watch
tests/greet_test.lua (0.02 s)
  ✓ greets by name
…
3 test(s) in 2 file(s): 3 passed, 0 failed (0.1 s)
── watching 5 files ──
── src/greet.lua changed: 1 test file ──
tests/greet_test.lua (0.02 s)
  ✓ greets by name

1 test(s) in 1 file(s): 1 passed, 0 failed (0.0 s)
── watching 5 files ──
```

- **First run**: every discovered file, as `luna test` does.
- **Dependencies**: each test file's child runs with its own load trace
  ([`run-watch.md`](run-watch.md)): the files it loaded are its
  dependencies, the test file itself included.
- **A change** (one batch of `fs.watch`) re-runs:
  - the test files whose dependencies include a changed file;
  - a test file that was created (in the watched test paths, matching
    `test_*.lua`/`*_test.lua`);
  - everything, rediscovered, when `Luna.toml` changes;
  - nothing when no test depends on the change (the separator says
    `no test depends on it`).
  A removed test file is dropped.
- Each run prints its blocks and its own summary; the exit code of a run
  does not end the watch. Ctrl-C ends it (and any running test file).
- The test paths (the arguments, or `[test] paths`) are watched
  recursively for new test files; other new files cause nothing until a
  test loads them.
- `--clear` clears the screen before each run. Separators go to stderr.

## Technical design

- `src/cmd/test/test.lua`: the runner becomes a function over a list of
  files; `--watch` loops: run, collect each child's trace, watch, wait
  for a batch, compute the affected files, run them.
- The trace of a test file is a temporary file per slot, passed in
  `LUNA_TRACE`.

## Testing strategy

`tests/watch/test_test.lua` (driven like `run_test.lua`): a temporary
project with two modules and two test files depending on different ones;
editing a module re-runs only its test; editing a test file re-runs it;
a new test file runs; editing an unrelated file runs nothing; editing
`Luna.toml` re-runs all; a failing run keeps watching; `INT` ends it with
no test process left.

## Success criteria

1. After the first run, only affected test files run.
2. New test files are picked up; removed ones are dropped.
3. Nothing keeps running after Ctrl-C.

## Decisions

1. Dependencies come from what each test file loaded (the trace), not
   from parsing `require`s.

### Taken during implementation

2. Separators name what happened (`src/a.lua changed`, `tests/c_test.lua
   created`, `... removed`, `N files changed`) and what runs (`1 test
   file`), or `nothing to run`.
3. Events are reduced to one per absolute path: a file can be watched
   both from a trace (absolute) and under a test path (relative).
4. Outside a project and without paths, `.` is watched recursively for
   new test files, as `luna test` searches it.
