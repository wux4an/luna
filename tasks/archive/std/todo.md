# Tasks: `@std`, `@std.test`, `luna test`, `@std.json`

Plan: [`tasks/plan.md`](plan.md). Each task: failing test first,
`xmake smoke` green and a commit. The ones that touch what is linked into luna or the
runtime also need `xmake bootstrap`.

- [x] **T1: specs and plan**
  - Acceptance: `internals/specs/{std,luna-test,std-json}.md`, `tasks/plan.md`, `tasks/todo.md`.
  - Files: `internals/specs/`, `tasks/`. (S)

- [x] **T2: std-core in `luna run`**
  - Acceptance: `@std.cc` in `src/std/cc/`; Lua `@std` modules embedded and preloaded; `require("std.cc") == require("@std.cc")`.
  - Verify: `tests/lua/run.sh`; `xmake bootstrap`.
  - Files: `src/std/`, `scripts/xmake/embed_lua.lua`, `src/core/compiler.c`, `src/runtime/runtime.c`, `xmake.lua`. (M)

- [x] **T3: `@std.test`**
  - Acceptance: the spec's API; deep `eq` with a path; `raises`; `file:line` in messages; an error outside `test` counts as a failure.
  - Verify: fixtures in `tests/lua/` run with `luna run`.
  - Files: `src/std/test/test.lua`, `tests/lua/`. (M)

- [x] **T4: `luna test`**
  - Acceptance: discovery in files/directories, `--filter`, one process per file, crash = failure, summary, exit code; in `luna --help`.
  - Verify: `tests/test/run.sh` (new, in `xmake smoke`); `tests/compiler/tools.sh` (help).
  - Files: `src/test/*.lua`, `src/cmd/cmd_test.{c,h}`, `src/main.c`, `xmake.lua`, `tests/test/`. (M)

- [x] **T5: migrate `tests/build/unit/` to `@std.test`**
  - Acceptance: no `case` helper; `xmake smoke` runs them with `luna test`.
  - Verify: `xmake smoke`.
  - Files: `tests/build/unit/*_test.lua`, `tests/build/run.sh`, `xmake.lua`. (M)

### Checkpoint 1
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T6: `@std.json` in `luna run`**
  - Acceptance: cJSON 1.7.19 pinned in `scripts/deps.lock`; the spec's API and rules; `---@meta` stub.
  - Verify: `tests/std/json_test.lua` with `luna test` (in `xmake smoke`); `xmake bootstrap`.
  - Files: `src/std/json/`, `src/std/std.c`, `xmake.lua`, `tests/std/`. (M)

- [x] **T7: `luna build` with Lua `@std` modules**
  - Acceptance: alias normalized; bytecode from the embedded source; a binary with `@std.test` and `std.test` runs with an empty environment.
  - Verify: `tests/build/build.sh`, `resolve` unit tests.
  - Files: `src/build/resolve.lua`, `src/core/compiler.c`, `tests/build/`. (M)

- [x] **T8: `luna build` with native modules**
  - Acceptance: `lib/luna/std/<name>/` installed; object per (target, mode, module) cached; only the used ones; json binary on the three targets (qemu); hello without `cJSON_` symbols and with the same size.
  - Verify: `tests/build/build.sh`, `runtime`/`codegen` unit tests; `xmake bootstrap`.
  - Files: `src/build/{runtime,codegen,main}.lua`, `src/runtime/runtime.{c,h}`, `xmake.lua`, `tests/build/`. (L → if it grows, split compilation/cache and codegen)

- [x] **T9: documentation**
  - Acceptance: AGENTS.md (status, layout, `@std` architecture, CLI, gotchas); implementation decisions in the specs; specs marked implemented.
  - Files: `AGENTS.md`, `internals/specs/`. (S)

### Final checkpoint
- [x] Success criteria of the three specs
- [x] `xmake smoke` and `xmake bootstrap` green; sizes measured (hello 262296 B, +json ~15 KB, +test ~10 KB)
