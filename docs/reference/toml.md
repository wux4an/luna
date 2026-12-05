---
title: Luna.toml
order: 20
---

# Luna.toml

`Luna.toml` marks a project. Luna reads it from the nearest directory that holds one, the current directory first and then each parent. The file has seven tables: `[package]`, `[build]`, `[test]`, `[tasks]`, `[lint]`, `[fmt]` and `[doc]`. Every table and every key is optional except `[package]`, its `name` and its `version`. Unknown tables and keys are errors.

A complete file with the defaults written out:

```toml
[package]
name = "greeter"
version = "0.1.0"
description = "Greets people."

[build]
entry = "src/main.lua"
output = "dist"
optimize = "speed"
targets = ["linux/amd64"]
allow = []

[test]
paths = ["tests", "src"]
timeout = 60
jobs = 0
```

## `[package]`

The package is required. Its name is the name of the project and of the binary.

| Key | Type | Default | Meaning |
|---|---|---|---|
| `name` | string | required | The package name: `[a-z][a-z0-9_-]*`, at most 64 characters. |
| `version` | string | required | `MAJOR.MINOR.PATCH`, such as `0.1.0`, with an optional `-` or `+` suffix. |
| `description` | string | none | A sentence about the project. |
| `modules` | string | `"src"` | Where a library project's modules are, for the projects that depend on it. |

## `[build]`

Settings of `luna build` in project mode. The flags of `luna build` override them.

| Key | Type | Default | Meaning |
|---|---|---|---|
| `entry` | path or `false` | `src/main.lua` | The program's entry script. `false` means there is no program: only the build script runs. |
| `output` | path | `dist` | The directory of the binaries. |
| `optimize` | `speed`, `size` or `debug` | `speed` | What the binary is optimized for. See [Targets and optimization modes](targets.md). |
| `targets` | array of strings | `[]` | The targets to build for, such as `"linux/arm64"`. An empty list means this machine. |
| `script` | path or `false` | `build.lua` | The build script, run before the build. `false` runs none. See [Run code before the build](../guides/build-script.md). |
| `allow` | array of strings | `[]` | Permissions the script has without asking: `net`, `run:<name>`, `env:<NAME>` and `read:<path>`. |

A path is relative to the project and cannot contain `.` or `..` components.

## `[test]`

Settings of `luna test`.

| Key | Type | Default | Meaning |
|---|---|---|---|
| `paths` | array of paths | `["tests", "src"]` | Where `luna test` looks for test files. |
| `timeout` | whole number of seconds | `60` | The time limit of each test file. `0` means no limit. |
| `jobs` | whole number | `0` | The test files that run at the same time. `0` means one per core. |

## `[tasks]`

The jobs of the project, run by `luna task`. Each task is a table named by its key: `[tasks.gen]`. See [Run the jobs of a project](../guides/project-tasks.md).

| Key | Type | Default | Meaning |
|---|---|---|---|
| `desc` | string | none | One line that `luna task` shows in its list. |
| `script` | path | none | A Lua file, run as `luna run <file>` from the project's root. |
| `luna` | array of strings | none | The arguments of luna itself: `["test", "--filter", "fs"]` runs `luna test --filter fs`. It cannot be empty. |
| `depends` | array of names | none | The tasks that run before this one, in the order written. |
| `env` | table of strings | none | Variables added to the task's environment. |

```toml
[tasks.check]
desc = "Everything to run before a commit"
depends = ["fmt", "lint", "test"]

[tasks.fmt]
luna = ["fmt", "--check"]
```

- A name matches `[a-z0-9][a-z0-9_:-]*` and has at most 64 characters.
- A task has at most one of `script` and `luna`. A task with neither is a group and needs `depends`.
- Every name in `depends` is a task, and no chain of `depends` leads back to its task.
- A `script` path is relative to the project and follows the rules of the paths above. The file may be missing when `Luna.toml` loads: `luna task` checks it when the task is about to run.
- Luna checks `[tasks]` every time it loads `Luna.toml`, whatever the command.

## `[dependencies]`

The libraries the project uses (see [Use libraries from others](../guides/dependencies.md)). A key is a dependency's name: `<host>/<path>`, the path of a git repository. A value is a requirement string, or a table with exactly one of `version` and `commit`. luna add writes this table, sorted, and keeps the comments on its lines; everything else in the file is left as it is. `Luna.lock` pins the exact files.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"
```

A git requirement `v1.2.0` means `>= 1.2.0, < 2.0.0` (`0.x`: below the next minor). A bad name is `E1201`, a bad value `E0603`.

## `[lint]`

Settings of `luna lint`, and of the checks that `luna build`, `luna run` and `luna test` make with it.

| Key | Type | Default | Meaning |
|---|---|---|---|
| `enabled` | boolean | `true` | `false` turns off the checks that `luna build`, `luna run` and `luna test` make. `luna lint` still runs. |
| `exclude` | array of strings | `[]` | Glob patterns of files the linter skips. |
| `globals` | array of strings | `[]` | Global names that are defined, for example `"love"`. |
| `levels` | table | `{}` | The level of each lint, by code, by name or by group. See below. |

The levels are `"allow"`, `"warn"` or `"deny"`. A group is one of `correctness`, `suspicious`, `style`, `complexity`, `perf`, `pedantic`, `annotations` and `doc`. A code or a name is one lint, for example `L3005` or `redundant-return`:

```toml
[lint.levels]
pedantic = "warn"
L3005 = "allow"
```

The command line changes these levels for one run: `-W`, `-A` and `-D` in [Lint your code](../guides/lint.md).

## `[fmt]`

Settings of `luna fmt`. Each key is an option of the formatter, with its name. The default is luna's style: two spaces, lines of 120 columns and double quotes. `exclude` is an array of glob patterns of files that `luna fmt` skips. `sort_requires` (`true` or `false`, default `true`) sorts the leading block of `local x = require("module")` lines by module.

| Option | Values | Default |
|---|---|---|
| `indent_style` | `space`, `tab` | `space` |
| `indent_size` | a whole number, 1 to 10000 | `2` |
| `tab_width` | a whole number, 1 to 10000 | `2` |
| `continuation_indent` | a whole number, 1 to 10000 | `2` |
| `max_line_length` | a whole number, 1 to 10000 | `120` |
| `quote_style` | `double`, `single`, `none` | `double` |
| `end_of_line` | `lf`, `crlf`, `cr`, `auto` | `lf` |
| `detect_end_of_line` | `true`, `false` | `false` |
| `insert_final_newline` | `true`, `false` | `true` |
| `table_separator_style` | `comma`, `semicolon` | `comma` |
| `trailing_table_separator` | `always`, `never`, `smart`, `keep` | `smart` |
| `call_arg_parentheses` | `always`, `keep`, `remove`, `remove_string_only`, `remove_table_only` | `always` |
| `break_table_list` | `smart`, `never`, `lazy` | `smart` |
| `remove_call_expression_list_finish_comma` | `true`, `false` | `true` |
| `space_around_table_field_list` | `true`, `false` | `true` |
| `space_before_function_open_parenthesis` | `true`, `false` | `false` |
| `space_before_function_call_open_parenthesis` | `true`, `false` | `false` |
| `space_before_closure_open_parenthesis` | `true`, `false` | `false` |
| `space_inside_function_call_parentheses` | `true`, `false` | `false` |
| `space_inside_function_param_list_parentheses` | `true`, `false` | `false` |
| `space_inside_square_brackets` | `true`, `false` | `false` |
| `space_around_table_append_operator` | `true`, `false` | `false` |
| `space_around_math_operator` | `true`, `false`, `no_space_asym` | `true` |
| `space_around_concat_operator` | `always`, `none`, `no_space_asym` | `always` |
| `space_around_logical_operator` | `true`, `false` | `true` |
| `space_after_comma` | `true`, `false` | `true` |
| `space_after_comma_in_for_statement` | `true`, `false` | `true` |
| `space_before_inline_comment` | `keep` or a number of spaces | `1` |
| `space_after_comment_dash` | `true`, `false` | `false` |
| `align_continuous_assign_statement` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_rect_table_field` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_inline_comment` | `true`, `false` | `false` |
| `align_function_params` | `true`, `false` | `false` |
| `align_call_args` | `true`, `false` | `false` |
| `align_array_table` | `true`, `false`, `contain_curly` | `false` |
| `align_if_branch` | `true`, `false` | `false` |
| `line_space_after_function_statement` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `fixed(2)` |
| `line_space_around_block` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `fixed(1)` |
| `line_space_after_local_or_assign_statement` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `max(2)` |
| `line_space_after_if_statement` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `max(2)` |
| `line_space_after_for_statement` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `max(2)` |
| `line_space_after_while_statement` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `max(2)` |
| `line_space_after_do_statement` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `max(2)` |
| `line_space_after_repeat_statement` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `max(2)` |
| `line_space_after_expression_statement` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `max(2)` |
| `line_space_after_comment` | `keep`, `fixed(N)`, `min(N)` or `max(N)` | `max(2)` |
| `end_statement_with_semicolon` | `keep`, `always`, `never`, `replace_with_newline`, `same_line` | `never` |
| `remove_leading_zero_in_float` | `true`, `false` | `false` |
| `keep_indents_on_empty_lines` | `true`, `false` | `false` |
| `auto_collapse_lines` | `true`, `false` | `false` |

For example, to use tabs and 100 columns:

```toml
[fmt]
indent_style = "tab"
max_line_length = 100
```

See [Format your code](../guides/format.md) for how the options apply.

## `[doc]`

Settings of `luna doc`: the site it builds and where its names link.

| Key | Type | Default | Meaning |
|---|---|---|---|
| `output` | path | `dist/doc` | The directory of the site. |
| `title` | string | the package name | The title of the site. |
| `logo` | path | none | An image in the top bar. It is also the icon unless `favicon` is set. |
| `favicon` | path | none | The icon of the site. |
| `accent` | `#rrggbb` | none | The accent color. Light and dark colors are derived from it. |
| `theme` | table | none | The site's colors, by name: see [`[doc.theme]`](#doctheme). |
| `css` | path | none | A stylesheet added after luna's own. |
| `fonts` | `luna` or `system` | `luna` | The fonts of the site. |
| `guides` | path | `docs` | The directory of the guide pages. |
| `source` | string | none | A URL with `{path}` and `{line}` for the "source" links. |
| `std_url` | string | none | Where the names of @std link. |
| `language` | `en`, `es`, `pt`, `fr`, `it`, `ro` or `ca` | `en` | The language of the site's interface and of the guides. Translations of the guides (`name.es.md`) are built under `es/`: see [Translate the guides](../guides/document.md#translate-the-guides). It is also the language of the headings that `luna doc` adds in the terminal and in Markdown (`## Functions`). |
| `exclude` | array of strings | `[]` | Modules that the site leaves out. |
| `private` | boolean | `false` | `true` documents private items too. |
| `links` | table of URLs | `{}` | The sites of other projects, by name: `links = { penlight = "https://example.com/penlight/" }`. |
| `examples` | array of paths | `["examples", "tests"]` | Where `luna doc` finds the calls of each function. |

See [Document your code](../guides/document.md).

### `[doc.theme]`

The colors of the site. `[doc.theme]` sets the light theme and `[doc.theme.dark]` the dark one. Each value is a color as `#rgb`, `#rrggbb` or `#rrggbbaa`. A name that is left out keeps luna's color:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"
text = "#333333"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
text = "#f8f8f2"
keyword = "#bd93f9"
string = "#f1fa8c"
```

| Name | What it colors |
|---|---|
| `background` | The page. |
| `text` | The text. |
| `muted` | Secondary text: the sidebar's pages, labels. |
| `border` | Lines and the edges of boxes. |
| `accent` | Headings and the signatures. |
| `accent_hover` | The accent under the pointer. |
| `link` | Every link, and the current page of the sidebar. |
| `link_hover` | A link under the pointer. |
| `sidebar` | The sidebar. |
| `sidebar_hover` | A page of the sidebar under the pointer. |
| `card` | The boxes of functions and tables. |
| `code` | Code blocks. |
| `inline_code` | Code inside a sentence. |
| `scrollbar` | The scrollbars. |
| `keyword` | Keywords in code (`local`, `function`, `if`). |
| `string` | Strings in code. |
| `comment` | Comments in code. |
| `number` | Numbers, `true`, `false` and `nil` in code. |
| `function` | Function names in code, commands in shell code, keys in TOML. |
| `type` | Types in signatures and code. |
| `operator` | Operators in code. |
| `annotation` | `---@` tags in Lua comments. |

The reader's switch between light and dark keeps working: it picks one of the two themes.

## Errors in Luna.toml

Luna checks the whole file before it runs a command. Each problem is one error with a code:

| Code | Problem | Example message |
|---|---|---|
| `E0601` | The file is not valid TOML. | `error[E0601]: missing right-bracket` |
| `E0602` | A table or a key is unknown. | `error[E0602]: Luna.toml: build.foo: unknown key` |
| `E0603` | A value has the wrong type or is out of range. | `error[E0603]: Luna.toml: build.optimize: must be speed, size or debug` |
| `E0604` | The package name does not match the pattern. | `error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)` |
| `E0605` | The version is not `MAJOR.MINOR.PATCH`. | `error[E0605]: Luna.toml: package.version: must be MAJOR.MINOR.PATCH (e.g. 0.1.0)` |
| `E0606` | A path leaves the project or is not clean. | `error[E0606]: Luna.toml: build.entry: must be a relative path inside the project, without . or .. components` |
| `E1002` | Tasks depend on each other in a circle. | `error[E1002]: Luna.toml: tasks.a.depends: dependency cycle: a → b → a` |
| `E1003` | `depends` names a task that does not exist. | `error[E1003]: Luna.toml: tasks.check.depends: tset is not a task` |
| `E1005` | A task has both `script` and `luna`. | `error[E1005]: Luna.toml: tasks.r: script and luna cannot both be set` |
| `E1006` | A task has nothing to run and no `depends`. | `error[E1006]: Luna.toml: tasks.check: has nothing to run: set script, luna or depends` |
| `E1008` | A task name does not match the pattern. | `error[E1008]: Luna.toml: tasks.Gen Docs: must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)` |

The messages above are copied from runs of luna. A `[package]` table that is missing gives `error[E0603]: Luna.toml: package: required table`.

## See also

- [The luna command](cli.md): the flags that override these settings.
- [Environment variables](environment.md): settings that do not belong in a project.
