# Spec: robust `luna test`

Status: **implemented**. Map: [`project.md`](project.md) (id `test-robust`).
Plan and tasks: `tasks/archive/projects/`.
Extends [`luna-test.md`](luna-test.md).

## Objective

`luna test` runs a project's tests from anywhere in it, fast (in
parallel), never hangs on a stuck test, and ends with a summary that says
exactly what failed.

## Behavior

- **Project mode:** without paths, inside a project, it runs the files
  under `[test] paths` (relative to the root); outside a project, `.` as
  today. Explicit paths are relative to the current directory.
- **Parallel:** `-j N` (default `[test] jobs`, or the number of cores).
  Each file runs in its own process with its output captured; a file's
  output is printed as one block when it finishes, in discovery order, so
  the output is the same whatever `-j` is.
- **Timeout:** `--timeout S` (default `[test] timeout`, or 60; 0 = none).
  A file still running after S seconds is killed and counts as one failure
  (`timed out after 60 s`), with whatever it printed.
- **Summary:** after the per-file blocks, the failed tests again with their
  file, name and message, then the totals and the elapsed time:

  ```
  failures:
    tests/greet_test.lua › greet > empty name
        tests/greet_test.lua:12: expected "hello", got "hello "

  12 test(s) in 3 file(s): 11 passed, 1 failed (0.8 s)
  ```

  Per file: `tests/greet_test.lua (0.12 s)` as the block header.
- Exit code 0 if everything passed, 1 otherwise (as today).

## Technical design

- `luna.internal.run` gains per-job options: capture stdout+stderr to a
  file, and a timeout (SIGKILL); it reports each job's exit code and
  whether it timed out.
- The child's report also carries each failure (name and message) so the
  parent can build the summary without parsing output.

## Testing strategy

`tests/test/run.sh`: project mode from a subdirectory; `-j 1` and `-j 4`
give identical output; a sleeping file is killed at the timeout and the
run fails fast; `--timeout 0` disables it; the failure summary lists every
failure with file, name and message; totals and times.

## Success criteria

1. No test file can hang `luna test` beyond its timeout.
2. The output does not depend on `-j`.
3. Every failure is listed again at the end.

## Decisions

### Taken during implementation

1. **A process pool instead of new `internal.run` options**:
   `luna.internal.pool()` returns a pool with `pool:spawn(args, output,
   timeout) -> id` and `pool:wait() -> id, code, timed_out, seconds`, so
   the parent starts files as slots free up. `internal.run` is unchanged.
2. Each job is spawned (`posix_spawn`) with its output file as stdout and
   stderr and in **its own process group**; the timeout kills the whole
   group (a test that spawns children cannot outlive it), and the group is
   also killed after the leader exits. The pool's `__gc` kills and reaps
   whatever is left.
3. `pool:wait` polls with `waitpid(WNOHANG)` every 5 ms: simple, no signal
   handlers, and precise enough for timeouts in seconds.
4. The report file is `<passed> <failed>\n` followed by `name\0message\0`
   per failure. A file that times out or exits without a report counts as
   one failure named after the file, shown as just the file in the summary.
5. In project mode, a default `[test] paths` entry that does not exist is
   skipped; an explicit path that does not exist is an error.
6. **Superseded (internals/specs/std-process.md):** the pool of decisions 1-3
   is gone. Each file is a `process.spawn` with `group = true`, its
   stdout and stderr captured together in memory (no temporary output
   file), a short `wait` in turn per running file, and `kill` of the
   group at the deadline. Ctrl-C now ends the running files too (it
   did not with the pool: they were in groups no one forwarded to).
