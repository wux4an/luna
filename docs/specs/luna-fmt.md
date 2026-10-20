# Spec: `luna fmt`

Status: **proposed** (2026-10-20). Map: [`tasks/tools-map.md`](../../tasks/tools-map.md)
(id `luna-fmt`). Plan: [`tasks/fmt/`](../../tasks/fmt/). The style was chosen
in [`tasks/fmt/style-form.txt`](../../tasks/fmt/style-form.txt).

## Objective

One command formats Lua as gofmt formats Go: `luna fmt` rewrites the
project's files in luna's style, `luna fmt --check` tells CI which files
are not. The style is strict by default (the same code always comes out
the same way), and a project may change any part of it in `Luna.toml`.
The formatter is EmmyLuaCodeStyle (`code_format`), already inside the
LuaLS luna compiles (docs/specs/luals.md): nothing from the host.

## Commands

```
luna fmt [paths…]            # rewrite the files (default: the project, or .)
luna fmt --check [paths…]    # rewrite nothing; list the files that would change, exit 1 if any
luna fmt -                   # stdin to stdout (editors)
```

- Paths are files or directories; directories are walked for `*.lua`,
  without `build/` and `deps/` at their top, hidden directories, and
  `[fmt] exclude`.
- A file that does not parse is left as it is and reported (E0901); the
  others are formatted. A formatted file always compiles: if it would
  not, it is left alone and reported as luna's bug (E0902).
- Formatting is idempotent: `luna fmt` twice changes nothing the second
  time.
- `--check` prints one line per file that would change, and the summary;
  exit code 1 when any would.
- Output: `luna fmt: formatted 3 file(s)` (or `3 file(s) would change`
  with `--check`), through `t()` (i18n), errors through `ui.fail` with
  their codes.

## The style

The default (the prototype's: 2 spaces, 80 columns, double quotes,
parentheses on every call; the user's choices in the form):

| Option | Default |
|---|---|
| `indent_style`, `indent_size`, `continuation_indent` | `space`, `2`, `2` |
| `max_line_length` | `80` |
| `quote_style` | `double` (a string holding `"` keeps its quotes) |
| `end_of_line`, `insert_final_newline` | `lf`, `true` |
| `table_separator_style`, `trailing_table_separator` | `comma`, `smart` (only when the table spans lines) |
| `call_arg_parentheses` | `always` (`f"x"` → `f("x")`, `f{x}` → `f({x})`) |
| `break_table_list`, `remove_call_expression_list_finish_comma` | `smart`, `true` |
| `space_around_table_field_list` | `true` (`{ a = 1 }`) |
| spaces before `(` (functions, calls, closures), inside `()` and `[]` | none |
| `space_around_table_append_operator`, `space_around_math_operator`, `space_after_comma` | `true` |
| `space_around_concat_operator` | `always` |
| `space_before_inline_comment`, `space_after_comment_dash` | `1`, `true` |
| every `align_*` | `false` (one changed line never moves a block) |
| `line_space_after_function_statement`, `line_space_around_block` | `fixed(1)` |
| the other `line_space_after_*` | `max(2)` (the author's blank lines, one at most) |
| `end_statement_with_semicolon` | `never` (`;` between two statements on a line stays) |
| `remove_leading_zero_in_float`, `keep_indents_on_empty_lines`, `auto_collapse_lines` | `false` |
| `sort_requires` (luna's own) | `true`: a file's leading block of `local x = require("…")` lines sorted by module |

## Configuration

```toml
[fmt]
exclude = ["vendor"]          # as [lint] exclude
indent_size = 4               # any option of the table above, by its name
max_line_length = 100
sort_requires = false
```

- Every option of the table may be set (the user: "all of this must be
  changeable by the user"); a name the formatter does not have, or a
  value it does not take, is an error (E0612, the strict schema of
  `Luna.toml`).
- luna writes the style to `.editorconfig` (its `[*.lua]` section, with
  a header saying it is generated from `Luna.toml`), so editors with
  EmmyLuaCodeStyle, StyLua-like plugins or plain EditorConfig agree:
  `luna fmt` and `luna init` (re)write it when it is luna's or missing;
  an `.editorconfig` luna did not write is left alone, with a warning
  that names the keys that differ.
- Outside a project, the default style.

## With `luna lint`

`codestyle-check` (L6007, pedantic, off by default) uses the same style
(LuaLS's `format.defaultConfig`): turned on, `luna lint` reports what
`luna fmt` would change. `luna build`, `run` and `test` never look at
formatting.

## Technical design

- `src/cmd/fmt/fmt.lua` (the command), `src/cmd/fmt/style.lua` (the
  default, `[fmt]`'s schema, the `.editorconfig` text), `src/cmd/fmt/
  requires.lua` (sorting the leading requires, on the tokens of
  `luna.cmd.test.scan`'s lexer or the compiler's: comments and strings
  never move).
- One LuaLS process formats every file: `luals.run_script` with a script
  of luna's (`src/luals/format.lua`, installed with the plugin) that
  reads a list of paths and the options and writes each result, so a
  project costs one start of LuaLS, not one per file.
- The result is checked with `luna.internal.compile` before a file is
  written; writes are atomic and keep the file's mode; a link's target is
  what changes (as `luna lint --fix`).
- Codes: `E09xx` for `luna fmt` (E0901 does-not-parse, E0902
  format-broke-code, E0903 editorconfig-differs as a warning W0901), in
  the registry with explanations.

## Testing strategy

- `tests/fmt/` (a suite): fixtures `input.lua` → `expected.lua` per group
  of options (basics, tables and calls, spaces, blank lines, requires),
  each also run twice (idempotent); `--check` exit codes and its list;
  stdin; a file that does not parse; `[fmt]` options changing the
  result; an unknown option or value; `.editorconfig` written, left
  alone, warned about; exclude; links and modes.
- `tests/build/unit/fmt_*_test.lua`: style merging and the
  `.editorconfig` text; the requires sorter.
- i18n: every message translated.

## Boundaries

- Always: the formatted code compiles and means the same (whitespace,
  quotes of the same string, parentheses of a call's single argument,
  separators and the order of the leading requires are all it changes).
- Never: a file written that did not change; a host formatter (StyLua);
  formatting through `luna build`.

## Success criteria

1. `luna fmt` on a project rewrites it in the style above; `--check` in
   CI fails on an unformatted file.
2. Every option of `[fmt]` changes the result as its name says; editors
   read the same style from the generated `.editorconfig`.
3. Formatting is idempotent and never breaks a file.

## Open question

1. luna's own code is 4 spaces and 120 columns: with the default style,
   `luna fmt` on this repository rewrites nearly every file. Options:
   run it once and keep the repository in luna's style (one large commit
   of formatting only), or keep the repository as it is (no
   `Luna.toml` at the root, so it would need an `[fmt]` somewhere).

## Decisions

1. EmmyLuaCodeStyle (inside LuaLS), not StyLua (Rust): nothing new to
   compile (the user, 2026-10-19).
2. The prototype's style, strict by default, every option changeable in
   `[fmt]`; `Luna.toml` is the source and luna generates `.editorconfig`
   (the user, 2026-10-20, through the form).
3. `luna fmt` rewrites; `--check` for CI; `-` for editors (the user).
4. `codestyle-check` reports formatting, off by default (the user).
