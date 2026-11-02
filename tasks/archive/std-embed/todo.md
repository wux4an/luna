# Tasks: `@std.embed`

Plan: [`tasks/plan.md`](plan.md). Each task: failing test first, `xmake
smoke` green and a commit. Tasks that touch what is linked into luna or the
runtime also need `xmake bootstrap`.

- [x] **T1: spec and plan**
  - Files: `internals/specs/std-embed.md`, `tasks/`. (S)

- [x] **T2: pattern matcher**
  - Acceptance: `src/std/embed/match.c` implements the spec's rules (Go `path.Match` per component, directories recursive, hidden skipped inside directories, explicit hidden included, no match = error, invalid patterns rejected, sorted output); exposed as `luna.internal.embed_match(dir, patterns)`; every `.c` of a module directory is compiled and mirrored.
  - Verify: `tests/build/unit/embed_match_test.lua`; `xmake bootstrap`.
  - Files: `src/std/embed/match.{c,h}`, `src/core/compiler.c`, `xmake.lua`, `tests/build/unit/`, fixtures. (M)

- [x] **T3: declaration detection**
  - Acceptance: `internal.compile` returns `embeds` and `embed_errors`; chained, local and upvalue forms, `file` and `files`, `std.embed` alias; non-literal arguments are errors with the line.
  - Verify: `tests/build/unit/compile_test.lua`.
  - Files: `src/core/compiler.c`, `tests/build/unit/compile_test.lua`. (M)

- [x] **T4: `@std.embed` in `luna run`**
  - Acceptance: `embed.files` / `embed.file` resolve on disk relative to the caller's file; the fs object (`read`, `exists`, `size`, `list`, `paths`); errors as in the spec; `---@meta` stub.
  - Verify: `tests/std/embed_test.lua` with fixtures; `xmake bootstrap`.
  - Files: `src/std/embed/{native.c,embed.lua}`, `src/std/std.{c,h}`, `tests/std/`. (M)

### Checkpoint 1
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T5: `luna build` with embedded files**
  - Acceptance: declarations collected and resolved at build time (errors with file:line); `#embed` per distinct file; declaration table in the runtime registry; binary output equals `luna run` after the assets are deleted, from another directory, also cross under qemu; a declaration the build missed fails at runtime; hello does not grow; a multi-megabyte asset builds.
  - Verify: `tests/build/build.sh`, unit tests of `resolve` and `codegen`; `xmake bootstrap`.
  - Files: `src/build/{resolve,codegen,main}.lua`, `src/runtime/runtime.{c,h}`, `src/std/embed/native.c`, `tests/build/`. (L → split codegen/runtime if it grows)

- [x] **T6: documentation**
  - Acceptance: AGENTS.md (status, `@std.embed`, CLI/build notes); spec decisions and status; `std.md` map gains `std-embed`; plan archived.
  - Files: `AGENTS.md`, `internals/specs/`, `tasks/`. (S)

### Final checkpoint
- [x] Spec success criteria met
- [x] `xmake smoke` and `xmake bootstrap` green
