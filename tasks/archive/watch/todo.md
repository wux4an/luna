# Tasks: `--watch`

Plan: [`tasks/plan.md`](plan.md). Each task: failing test first, `xmake
smoke` green and a commit. Tasks that touch what is linked into luna or the
runtime also need `xmake bootstrap`.

- [x] **T1: specs and plan**
  - Files: `internals/specs/{watch,std-fs-watch,run-watch,test-watch}.md`, `tasks/`. (S)

- [x] **T2: `fs.watch` model with the polling backend**
  - Acceptance: the spec's API and event rules (one event per path from before/after states, batches with debounce and a 1 s cap, files not yet created, directories, `recursive` with new subdirectories, removed directories) with `poll`.
  - Verify: `tests/std/fs_test.lua` (watch, `poll = 0.02`), run and binaries.
  - Files: `src/std/fs/fs.lua`, tests. (M)

- [x] **T3: inotify backend**
  - Acceptance: the same tests pass with the default backend (`backend == "inotify"`); atomic saves; overflow rescans; fallback to polling when inotify cannot be used.
  - Verify: `tests/std/fs_test.lua` for both backends, also under qemu; `xmake bootstrap`.
  - Files: `src/std/fs/{native.c,fs.lua}`, tests. (M)

- [x] **T4: load trace**
  - Acceptance: `LUNA_TRACE` lists the entry, every module loaded from disk and `@std.embed` disk reads, appended as loaded; unset for the program's children; nothing in binaries.
  - Verify: `tests/lua/run.sh`; `xmake bootstrap`.
  - Files: `src/runtime/runtime.{c,h}`, `src/std/embed/native.c`, tests. (S)

### Checkpoint 1
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T5: `luna run --watch`**
  - Acceptance: the spec's command, restarts on loaded files only, TERM then KILL, programs that end and servers, late requires, syntax error fixed by saving, `--clear`, project mode, Ctrl-C.
  - Verify: `tests/watch/run_test.lua` (in `xmake smoke`); `xmake bootstrap`.
  - Files: `src/cmd/cmd_run.c`, `src/run/watch.lua`, `xmake.lua`, `tests/watch/`. (L)

- [x] **T6: `luna test --watch`**
  - Acceptance: full first run, then only affected files; new and removed test files; `Luna.toml` re-runs all; failures keep watching; Ctrl-C.
  - Verify: `tests/watch/test_test.lua`.
  - Files: `src/test/{main,cli}.lua`, `tests/watch/`. (M)

- [x] **T7: documentation**
  - Acceptance: AGENTS.md, README (watch in the tour and the status table), help text; specs marked implemented with their decisions; plan archived.
  - Files: `AGENTS.md`, `README.md`, `src/main.c`, `internals/specs/`, `tasks/`. (S)

### Final checkpoint
- [x] Every spec's success criteria met
- [x] `xmake smoke` and `xmake bootstrap` green
