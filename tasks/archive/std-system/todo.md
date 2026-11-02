# Tasks: `@std` system modules

Plan: [`tasks/plan.md`](plan.md). Each task: failing test first, `xmake
smoke` green and a commit. Tasks that touch what is linked into luna or the
runtime also need `xmake bootstrap`.

- [x] **T1: specs and plan**
  - Files: `internals/specs/std-{system,conventions,path,fs,env,time,process}.md`, `tasks/`. (S)

- [x] **T2: error convention**
  - Acceptance: `src/std/errors.h` (`luna_std_fail_errno`, `luna_std_fail`, `luna_std_errno_code`) with the spec's code table; `json.decode`, `toml.decode` and `embed` return codes.
  - Verify: `tests/std/conventions_test.lua` + existing json/toml/embed tests; `xmake bootstrap`.
  - Files: `src/std/errors.h`, `src/std/{json,toml,embed}/native.c`, `xmake.lua` (install), tests. (M)

- [x] **T3: mixed modules + `fs.read`/`write`/`append` + binary parity harness**
  - Acceptance: a mixed module works in `luna run` and binaries; `@std.fs.native` rejected from user code; `read`/`write`/`append` with `parents`, `mode`, `atomic` and codes (modes and "no temporary left" are checked in T5, with `stat`/`list`); every `tests/std/*_test.lua` also runs as a built binary (cross under qemu when available).
  - Verify: `tests/std/fs_test.lua`, `tests/std/binaries.sh`, resolve unit tests; `xmake bootstrap`.
  - Files: `scripts/xmake/embed_lua.lua`, `xmake.lua`, `src/std/std.{c,h}`, `src/build/resolve.lua`, `src/std/fs/`, tests. (L → split registration/resolve if it grows)

### Checkpoint 1
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T4: `@std.path`**
  - Acceptance: the spec's functions and tables (Go's filepath cases adapted).
  - Verify: `tests/std/path_test.lua` (run and binary).
  - Files: `src/std/path/path.lua`, tests. (S)

- [x] **T5: `fs` metadata, directories, moving and copying**
  - Acceptance: `stat`/`lstat`/`exists`/`is_file`/`is_dir`, modes as strings, `list`, `mkdir`, `remove` (with the refusals), `rename`, `copy`, `symlink`/`readlink`/`link`, `chmod`, `touch`, `absolute`/`realpath`, `temp_file`/`temp_dir`; every error code.
  - Verify: `tests/std/fs_test.lua`.
  - Files: `src/std/fs/{native.c,fs.lua}`, tests. (L)

- [x] **T6: `fs` open files and standard streams**
  - Acceptance: `fs.open` with every `how`, file methods, `fs.lines`, `fs.stdin/stdout/stderr`; order kept with `print`.
  - Verify: `tests/std/fs_test.lua` (streams through a child `luna run`).
  - Files: `src/std/fs/{native.c,fs.lua}`, tests. (M)

- [x] **T7: `fs.walk` and `fs.glob`**
  - Acceptance: walk order, options, `skip`, cycles, error entries; glob with `**`, dot files, invalid patterns; `@std.embed` unchanged.
  - Verify: `tests/std/fs_test.lua`, embed tests.
  - Files: `src/std/fs/{native.c,fs.lua}`, tests. (M)

- [x] **T8: luna's internals on `@std.fs`**
  - Acceptance: `luna.internal` has no `stat`/`mkdir_p`/`list`/`realpath`; build, test, init and project use `@std.fs`; behavior unchanged.
  - Verify: whole `xmake smoke`; `xmake bootstrap`.
  - Files: `src/core/compiler.c`, `src/{build,test,project}/*.lua`. (M)

### Checkpoint 2
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T9: `@std.env`**
  - Acceptance: variables, `expand`, `cwd`/`chdir`, platform fields from the target, user and XDG directories, identity; codes.
  - Verify: `tests/std/env_test.lua`; `env.target` of cross binaries under qemu.
  - Files: `src/std/env/`, tests. (M)

- [x] **T10: `@std.time` clocks and durations**
  - Acceptance: `now`, `monotonic`, `sleep`, constants, `format_duration`/`parse_duration`.
  - Verify: `tests/std/time_test.lua`.
  - Files: `src/std/time/`, tests. (S)

- [x] **T11: `@std.time` calendar and text**
  - Acceptance: `date`/`from_date` (local, UTC, offsets), `format` with every directive, `parse` of RFC 3339 forms and layouts with error positions.
  - Verify: `tests/std/time_test.lua` (with `TZ` fixed for a child).
  - Files: `src/std/time/`, tests. (M)

### Checkpoint 3
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T12: `process.run`, `output`, `which`, `exec`**
  - Acceptance: argument arrays, `PATH` lookup, options and results, no deadlock (10 MB both ways), timeouts that stop the tree, Ctrl-C forwarding (its `INT` test needs a live handle: T13), codes.
  - Verify: `tests/std/process_test.lua` (children are `luna run` scripts).
  - Files: `src/std/process/`, tests. (L)

- [x] **T13: `process.spawn`**
  - Acceptance: the child API, `wait` with a timeout, handles stopped when collected, `detach`, Ctrl-C with live handles.
  - Verify: `tests/std/process_test.lua`.
  - Files: `src/std/process/`, tests. (M)

- [x] **T14: `luna test` on `@std.process`**
  - Acceptance: `luna.internal.pool`/`run` replaced by the process core (per-pid waits); Ctrl-C during `luna test` leaves no test process alive; output unchanged.
  - Verify: `tests/test/run.sh` (+ an `INT` case); `xmake bootstrap`.
  - Files: `src/core/compiler.c`, `src/test/main.lua`, `src/build/*.lua`, tests. (M)

- [x] **T15: documentation**
  - Acceptance: AGENTS.md (status, std layout with mixed modules, conventions, gotchas), README's `@std` table; specs marked implemented with their decisions; plan archived.
  - Files: `AGENTS.md`, `README.md`, `internals/specs/`, `tasks/`. (S)

### Final checkpoint
- [x] Every spec's success criteria met
- [x] `xmake smoke` and `xmake bootstrap` green
