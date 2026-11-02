# Tasks: `luna build`

Plan: [`tasks/plan.md`](plan.md). Each task ends with `xmake smoke`
green and a commit.

## Phase 1: Foundation

- [x] **T1: Common entry in `src/runtime/`** (refactor, no behavior change)
  - Acceptance: `luna run` uses `runtime.c`; output, `arg`, traceback and exit code identical to today.
  - Verify: `tests/lua/run.sh` passes unchanged; `xmake smoke`.
  - Files: `src/runtime/runtime.{c,h}`, `src/cmd/cmd_run.c`, `xmake.lua`. (S)

- [x] **T2: `luna.internal.compile`**
  - Acceptance: returns bytecode + `requires {name,line}` + `dynamic {line}`; syntax error with file:line; the four literal forms, nested functions, comments/strings without false positives, `pcall(require, …)` and aliases as dynamic.
  - Verify: `tests/build/unit/compile_test.lua` (written first, fails, then passes) via `luna run`.
  - Files: `src/core/compiler.{c,h}`, `src/cmd/cmd_run.c` (preload), `tests/build/unit/compile_test.lua`, `tests/build/run.sh`, `xmake.lua`. (M)

- [x] **T3: Embedded pipeline, CLI and targets**
  - Acceptance: xmake embeds `src/build/*.lua`; `luna build --help` and argument errors; `targets.resolve` accepts `os/arch`, `arch` and triples, rejects unsupported ones with a clear message (the "not installed" check moved to T6, which has the prefix).
  - Verify: `tests/build/unit/targets_test.lua`, `tests/build/unit/cli_test.lua`; a rebuild without changes recompiles nothing.
  - Files: `src/cmd/cmd_build.{c,h}`, `src/main.c`, `src/build/{main,cli,targets}.lua`, `xmake.lua`. (M)

### Checkpoint 1
- [x] `xmake smoke` and `xmake bootstrap` green (the generated file does not break the fixed point)

## Phase 2: Pipeline

- [x] **T4: Module resolution**
  - Acceptance: resolves from the entry's directory and `lib/`, recursively, with cycles; ignores Lua's stdlib; rejects `@std.cc`; missing module = error with the paths tried and file:line; dynamic ones = warning.
  - Verify: `tests/build/unit/resolve_test.lua` with fixture trees.
  - Files: `src/build/resolve.lua`, `tests/build/unit/resolve_test.lua`, `tests/build/fixtures/…`. (S)

- [x] **T5: Native helpers and prefix**
  - Acceptance: `luna.internal` exposes `mkdir_p`, `list`, `stat`, `sha256`, `run_jobs(argv_list, max)`, `self_exe`, `prefix`, `cpus`, `pid` (`run` instead of `run_jobs`); `luna_backend_prefix()` in the C API.
  - Verify: `tests/build/unit/internal_test.lua` (sha256 against known vectors, run_jobs with failures); `xmake bootstrap`.
  - Files: `src/core/compiler.c`, `src/backend/{luna_backend.h,driver.cpp}`, `tests/build/unit/internal_test.lua`. (M)

- [x] **T6: Runtime per target and cache**
  - Acceptance: target not installed = clear error; sources in `lib/luna/runtime/`; `runtime.o` per (target, mode) compiled in parallel, joined with `ld.lld -r`, written atomically; the second build reuses it; no cache variable = explicit error.
  - Verify: `tests/build/build.sh` cache cases.
  - Files: `src/build/runtime.lua`, `xmake.lua`, `tests/build/build.sh`. (M)

- [x] **T7: Codegen and link — hello world end to end**
  - Acceptance: `luna build hello.lua` produces a static binary that runs under `env -i`; local modules and modules from `lib/`; `arg`, `...`, `os.exit`, error with a traceback and code ≠ 0 same as `luna run`; atomic output; hello world < 400 KB.
  - Verify: `tests/build/build.sh`.
  - Files: `src/build/{codegen,main}.lua`, `src/runtime/runtime.c`, `tests/build/build.sh`, `tests/build/fixtures/…`. (M)

### Checkpoint 2
- [x] The full flow works; `xmake smoke` and `xmake bootstrap` green
- [x] Review with a human

## Phase 3: Completion

- [x] **T8: Modes, cross and errors**
  - Acceptance: `-O speed|size|debug` with the spec's flags; `--target linux/arm64` and `linux/rv64` run under qemu; every build error of the spec tested; `-v` shows commands.
  - Verify: `tests/build/build.sh`.
  - Files: `src/build/{main,runtime,codegen}.lua`, `tests/build/build.sh`. (S)

- [x] **T9: Documentation**
  - Acceptance: `AGENTS.md` (status, layout, internal `luna.*`), spec marked as implemented, `internals/compiler.md` if anything in the backend changed.
  - Verify: review.
  - Files: `AGENTS.md`, `internals/specs/luna-build.md`, `internals/compiler.md`. (S)

### Final checkpoint
- [x] Every success criterion of the spec met
- [x] `xmake smoke` and `xmake bootstrap` green
