# Todo: error codes and `luna lint`

Every task: a failing test first, the suites it touches green, one
commit; every new code with its explanation and fixture.

- [x] **T1: the registry and `luna --explain`** (src/cmd/diagnostics/codes*.lua, src/cmd/explain/, tests/build/unit/codes_test.lua)
  - Acceptance: a code's entry (code, name, kind, group, level, summary,
    explain with an example and its fix); lookup by code or name;
    `luna --explain E0101` and `luna --explain unexpected-symbol`; an
    unknown one suggests the closest; the E01 range complete.
  - Verify: unit tests (unique, in range, complete), the command's output.
- [x] **T2: the renderer** (src/cmd/diagnostics/render.lua)
  - Acceptance: rustc's layout (header, `-->`, gutter, source line,
    carets under the span, `help:`, `note:`), multi-line spans, tabs,
    wide characters; colors only on a terminal; short and JSON forms.
  - Verify: unit tests against expected text.
- [x] **T3: a running program's errors** (src/runtime/runtime.c, src/cmd/diagnostics/classify.lua, src/cmd/run/, the E01 and E02 ranges)
  - Acceptance: under `luna run`/`luna test`, a syntax or runtime error
    is printed with its code and source line; binaries unchanged.
  - Verify: tests/lint/ fixtures per code; tests/run still green.
- [x] **T4: luna's own errors** (ui.fail and its callers, @std.cli's usage errors, the E03–E08 and W ranges)
  - Acceptance: every error luna prints has its code; `luna --explain` knows it.
  - Verify: a fixture per code; a test that scans src/cmd for errors without a code.
- [x] **T5: `luna lint`** (src/cmd/lint/, luals.check options, the L ranges for LuaLS's diagnostics)
  - Acceptance: paths, `[lint]` in Luna.toml, `-W/-A/-D`, `--format`, `--list`, `--explain`, exit codes; `---@diagnostic` comments.
  - Verify: fixtures per lint code.
- [x] **T6: luna's own lints** (src/luals/plugin.lua, src/luals/core/diagnostics/*, the `xx50+` codes)
  - Verify: a fixture per lint that fires and one that must not.
- [x] **T7: the cache**
  - Verify: a second `luna lint` of an unchanged project starts no LuaLS.
- [x] **T8: `--fix`**
  - Verify: `.fixed.lua` per fixable lint; a second lint finds nothing fixable.
- [x] Checkpoint (every suite, bootstrap; review at the end)
- [x] **T9: the middleware** (`luna build`, `luna run`/`test` on failure, `LUNA_LINT`, `--no-lint`, `[lint] enabled`)
- [x] **T10: dogfooding** (`luna lint` on this repository; its errors fixed)
- [x] **T11: docs** (`docs/errors.md` generated and checked, AGENTS.md, README, the spec)
- [ ] Adversarial review of the whole lint work (fresh context), cross-model offer; then the plan goes to tasks/archive/lint/
