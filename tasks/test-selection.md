# Plan: tests that follow the change

Spec: [`internals/specs/test-selection.md`](../internals/specs/test-selection.md).

- [x] The documentation site out of `xmake`'s default build (`xmake tour`, `luna task tour`/`all`/`check`);
      the test that reads it is skipped, with the reason, until its stamp is current (`scripts/lib/tour.lua`).
- [x] `LUNA_REACH` in the runtime: loads from disk, `require` (and by whom), natives; one append at exit;
      children get it (`@std.process`, `luna test` per file); `luna.internal.reach_reset` after the command line starts.
- [x] `cpus` from `sched_getaffinity`; `luna test` defaults to the allowed cores less one; `LUNA_TEST_JOBS`.
- [x] `tests/lib/reach.lua` (the maps), `tests/lib/suites.lua` (selection, unit-tested), `tests/lib/env.sh`.
- [x] `tests/run.lua`: the changes decide by default, `--changed <ref>`, `--why`, only the chosen items per suite,
      niced, maps recorded as suites pass.
- [x] Every `tests/*/run.sh` takes the items it is asked for.
- [x] AGENTS.md, tests/README.md, Justfile, `xmake smoke`, tests.md.
- [x] End to end on a git worktree (see the spec, "Result").
- [ ] The bootstrap, once, by whoever schedules it: C changed (runtime.c, compiler.c, std.c).
