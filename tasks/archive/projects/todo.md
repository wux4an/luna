# Tasks: projects

Plan: [`tasks/plan.md`](plan.md). Each task: failing test first, `xmake
smoke` green and a commit. Tasks that touch what is linked into luna or the
runtime also need `xmake bootstrap`.

- [x] **T1: specs and plan**
  - Files: `internals/specs/{project,std-toml,luna-init,build-project,test-robust}.md`, `tasks/`. (S)

- [x] **T2: `@std.toml`**
  - Acceptance: tomlc17 pinned in `scripts/deps.lock` (a release tag); `toml.decode` with the spec's type mapping and errors with the line; stub.
  - Verify: `tests/std/toml_test.lua`; `xmake bootstrap`.
  - Files: `src/std/toml/`, `src/std/std.{c,h}`, `tests/std/`. (M)

- [x] **T3: `luna.project`**
  - Acceptance: root discovery; strict schema with defaults; errors naming the key; paths confined to the root; the build and test pipelines can load it (`@std` preloaded).
  - Verify: `tests/project/unit/*_test.lua` (run by `xmake smoke`).
  - Files: `src/project/*.lua`, `src/cmd/cmd_{build,test}.c`, `xmake.lua`, `tests/project/`. (M)

- [x] **T4: root-relative chunknames**
  - Acceptance: `luna run`, `luna test` children and binaries use chunknames relative to the project root (or the entry's directory for a single file); module search from that root regardless of the current directory; `@std.embed` on disk resolves from the root; run/binary parity kept.
  - Verify: existing suites updated; new cases run from other directories; `xmake bootstrap`.
  - Files: `src/runtime/runtime.{c,h}`, `src/cmd/cmd_run.c`, `src/test/child.lua`, `src/build/resolve.lua`, `src/std/embed/native.c`, tests. (L → split run/build if it grows)

### Checkpoint 1
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T5: `luna init`**
  - Acceptance: the spec's command, files, name validation, conflicts listed and nothing written, nested-project refusal, native `.git`; the new project runs, tests and builds.
  - Verify: `tests/project/init.sh`.
  - Files: `src/project/init.lua` (+ templates), `src/cmd/cmd_init.{c,h}`, `src/main.c`, `tests/project/`. (M)

- [x] **T6: project mode for `luna build` and `luna run`**
  - Acceptance: no-argument build/run from any subdirectory; flags override `Luna.toml`; repeated `--target` and `[build] targets` with `dist/<name>-<os>-<arch>`; `-o` only with one target; `luna run -- args`; the build report and `-q`.
  - Verify: `tests/project/build.sh`, unit tests of the CLI.
  - Files: `src/build/{cli,main}.lua`, `src/cmd/cmd_run.c`, tests. (M)

- [x] **T7: reproducible builds**
  - Acceptance: the same project built from two copies at different paths, and from different directories, is byte-identical in speed, size and debug.
  - Verify: `tests/project/build.sh`; `xmake bootstrap`.
  - Files: `src/build/{runtime,main}.lua`, tests. (S)

### Checkpoint 2
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T8: robust `luna test`**
  - Acceptance: project mode; `-j` with output independent of it; `--timeout` kills stuck files; failure summary with file, name and message; per-file times.
  - Verify: `tests/test/run.sh`; `xmake bootstrap` (internal.run changes).
  - Files: `src/core/compiler.c`, `src/test/*.lua`, `src/std/test/test.lua`, tests. (M)

- [x] **T9: documentation**
  - Acceptance: AGENTS.md (status, CLI, project layout, gotchas); specs marked implemented with their decisions; plan archived.
  - Files: `AGENTS.md`, `internals/specs/`, `tasks/`. (S)

### Final checkpoint
- [x] Every spec's success criteria met
- [x] `xmake smoke` and `xmake bootstrap` green
