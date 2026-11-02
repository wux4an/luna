# Plan: `luna fmt`

Spec: [`internals/specs/luna-fmt.md`](../../internals/specs/luna-fmt.md). The style: [`style-form.txt`](style-form.txt).

## Order

1. Spike: `code_format` with the default style on sample files and on
   luna's own sources; which options behave as the form says, which do
   not (recorded in the spec).
2. The style: defaults, `[fmt]`'s schema in `luna.cmd.lib.config`, the
   `.editorconfig` text (unit tests).
3. The format script inside LuaLS (`src/luals/format.lua`) and its
   driver: one LuaLS for all files, the compile check, atomic writes.
4. `luna fmt` the command: paths, exclude, `--check`, `-`, codes, i18n.
5. Sorting the leading requires.
6. `.editorconfig` written by `luna fmt` and `luna init`; the warning for
   one luna did not write.
7. `codestyle-check` with the same style in `luna lint`.
8. Docs (spec, AGENTS.md, README, errors.md), the adversarial review,
   the cross-model offer; plan archived.

## Risks

| Risk | Mitigation |
|---|---|
| An option of EmmyLuaCodeStyle does not do what its name says, or breaks code | the spike checks each against fixtures; every result is compiled before it is written |
| Not idempotent | every fixture is formatted twice in the tests |
| One LuaLS start per file is slow | one process formats the whole list |
| The repository's own style (4 spaces, 120 columns) | the open question in the spec, decided before dogfooding |
