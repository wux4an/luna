# Spec: `luna fmt`

Status: **implemented** (2026-10-20). Map: [`tasks/tools-map.md`](../../tasks/tools-map.md)
(id `luna-fmt`). Plan: [`tasks/archive/fmt/`](../../tasks/archive/fmt/). The style was chosen
in [`tasks/archive/fmt/style-form.txt`](../../tasks/archive/fmt/style-form.txt).

## Objective

One command formats Lua as gofmt formats Go: `luna fmt` rewrites the
project's files in luna's style, `luna fmt --check` tells CI which files
are not. The style is strict by default (the same code always comes out
the same way), and a project may change any part of it in `Luna.toml`.
The formatter is EmmyLuaCodeStyle (`code_format`), already inside the
LuaLS luna compiles (internals/specs/luals.md): nothing from the host.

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

The default (the prototype's: 2 spaces, double quotes,
parentheses on every call; the user's choices in the form):

| Option | Default |
|---|---|
| `indent_style`, `indent_size`, `continuation_indent` | `space`, `2`, `2` |
| `max_line_length` | `120` (the form said 80: at 80 the formatter breaks lines inside expressions, `x = d` + `.column`, 142 times in this repository; 9 at 120) |
| `quote_style` | `double` (a string holding `"` keeps its quotes) |
| `end_of_line`, `insert_final_newline` | `lf`, `true` |
| `table_separator_style`, `trailing_table_separator` | `comma`, `smart` (only when the table spans lines) |
| `call_arg_parentheses` | `always` (`f"x"` → `f("x")`, `f{x}` → `f({x})`) |
| `break_table_list`, `remove_call_expression_list_finish_comma` | `smart`, `true` |
| `space_around_table_field_list` | `true` (`{ a = 1 }`) |
| spaces before `(` (functions, calls, closures), inside `()` and `[]` | none |
| `space_around_math_operator`, `space_after_comma` | `true` (`a + b`, also `t[#t + 1]`) |
| `space_around_table_append_operator` | `false`: `true` is EmmyLuaCodeStyle's exception that writes `t[#t+1]` |
| `space_around_concat_operator` | `always` |
| `space_before_inline_comment` | `1` |
| `space_after_comment_dash` | `false`: comments as written (`true` also rewrites `---@param` as `--- @param`) |
| every `align_*` | `false` (one changed line never moves a block) |
| `line_space_after_function_statement` | `fixed(2)`: one blank line after `function x()` (N counts line breaks; `local function` has no rule: its blank lines stay) |
| `line_space_around_block` | `fixed(1)`: none at a block's edges |
| the other `line_space_after_*` | `max(2)` (the author's blank lines, one at most) |
| `end_statement_with_semicolon` | `never` (`;` between two statements on a line stays) |
| `remove_leading_zero_in_float`, `keep_indents_on_empty_lines`, `auto_collapse_lines` | `false` |
| `sort_requires` (luna's own) | `true`: a file's leading block of `local x = require("…")` lines sorted by module |

## What the spike found (F1, 2026-10-20)

- The style goes to `code_format` through `set_default_config`
  (`format`'s third argument only takes `insertSpaces` and `tabSize`).
- One pass is not idempotent on 251 of luna's 314 Lua files (a call
  broken across lines is indented again on the next pass). `luna fmt`
  formats until the text stops changing: at most 4 passes on this
  repository, 10 allowed; a file that does not settle is left alone and
  reported (E0903). The whole repository takes about 4 s in one LuaLS.
- Every result compiled, but one file that did not compile before
  (`scripts/xmake/psl.lua`, xmake's Lua 5.4).
- `max_line_length` is a target: long strings, comments and expressions
  EmmyLuaCodeStyle does not break stay longer (about 3000 lines of the
  repository past 80 columns).
- At 80 columns the formatter breaks expressions at odd places (`x = d`
  then `.column` on the next line): 142 such breaks in this repository,
  42 at 100, 9 at 120, 2 with no limit. The default width is 120 (the
  user, 2026-10-20).
- `fixed(N)`, `min(N)`, `max(N)` count line breaks: one blank line is
  `fixed(2)`. `line_space_after_function_statement` covers `function
  x()` only, not `local function`.
- `space_after_comment_dash = true` also rewrites annotations (`---@param`
  → `--- @param`): the default is `false`, comments as written (the form
  said `true`; the user is told).
- `space_around_table_append_operator` reads backwards: `true` is the
  exception `t[#t+1]`; luna's default is `false` (the form's answer was
  `t[#t + 1]`).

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
  value it does not take, is an error of `Luna.toml` like any other
  (E0602 unknown-key, E0603 wrong-type).
- luna writes the style to `.editorconfig` (its `[*.lua]` section, with
  a header saying it is generated from `Luna.toml`), so editors with
  EmmyLuaCodeStyle, StyLua-like plugins or plain EditorConfig agree:
  `luna fmt` and `luna init` (re)write it when it is luna's or missing;
  an `.editorconfig` luna did not write is left alone, with a warning
  that names the keys that differ.
- Outside a project, the default style.

## With `luna lint`

`codestyle-check` (L6007, pedantic, off by default) is `luna fmt`
itself: turned on, `luna lint` runs luna fmt's formatter on the files it
checks (`[fmt]`'s style and exclude, `[lint]`'s exclude too) and reports
each file luna fmt would change, at the first line that would differ.
LuaLS's own codestyle-check stays off: it reads a project's own
`.editorconfig` and knows nothing of luna's checks (sorted requires, the
same-program check). `luna build`, `run` and `test` never look at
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
- The result is checked before a file is written: the original and the
  result must compile to the same bytecode, line numbers aside
  (`luna.cmd.fmt.same`), so a result that would not compile or would do
  something else is refused (E0902). Sorting requires comes after that
  check and is safe by construction (only exact `local x =
  require("lit")` lines with distinct names). A file is written only if
  it still holds what luna read (else W0902); writes are atomic and keep
  the file's mode, except for a file with hard links (written in place)
  and a read-only one (refused); a link's target is what changes (as
  `luna lint --fix`). An explicit path that is neither a file nor a
  directory (a FIFO) is an error.
- Codes: `E09xx` for `luna fmt` (E0901 unformattable, E0902
  format-breaks-code, E0903 format-unstable, W0901 editorconfig-differs,
  W0902 changed-while-formatting), in the registry with explanations.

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

## Decisions

1. EmmyLuaCodeStyle (inside LuaLS), not StyLua (Rust): nothing new to
   compile (the user, 2026-10-19).
2. The prototype's style, strict by default, every option changeable in
   `[fmt]`; `Luna.toml` is the source and luna generates `.editorconfig`
   (the user, 2026-10-20, through the form).
3. `luna fmt` rewrites; `--check` for CI; `-` for editors (the user).
4. `codestyle-check` reports formatting, off by default (the user).
5. luna's own code takes luna's style: once `luna fmt` works, it runs on
   the repository in one commit of formatting only, and the repository
   stays formatted (the user, 2026-10-20).
6. The default width is 120 columns, not the form's 80 (the user,
   2026-10-20, after the measure in "What the spike found").
7. After the adversarial review (2026-10-20): a result is written only
   if it is the same program as the file (their bytecode compared, line
   numbers aside), since EmmyLuaCodeStyle can change a long string's
   trailing spaces and an option can turn `a - -b` into a comment;
   sorting requires takes only exact `local x = require("lit")` lines
   with distinct names, and no file opening with a long comment; a file
   saved while luna formats it is left alone (W0902); a read-only file
   is refused and one with hard links written in place; option numbers
   go up to 10000; `table_separator_style`'s `none` and `only_kv_colon`
   are gone (they change what a table means); luna's `.editorconfig`
   has no `root = true`; `codestyle-check` is luna fmt itself, not
   LuaLS's. A path of another project is formatted with the style of
   the project the command runs in (a known limit).
8. Without paths, `luna fmt` works on the project and needs a
   `Luna.toml` here or above (2026-11-04). Outside a project it fails
   at once with E0904, before the formatter starts; there it works only
   on what is named: files, directories (also what the shell's `*`
   expands to) or `-` for stdin. Inside a project both forms work as
   before. `luna lsp` is not affected (an editor opens any folder).
   Before, no paths outside a project meant "the current directory",
   which formatted whatever folder the command was run in.
