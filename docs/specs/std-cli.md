# Spec: `@std.cli`

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
(id `std-cli`, decision 3).

## Objective

Command-line programs with little code and good manners: typed flags
and arguments, subcommands, generated help, clear errors with
suggestions, environment fallbacks, and the interactive parts (prompts,
spinners, progress bars, tables). luna's own CLI will be rebuilt on it.

## API

```lua
local cli = require("@std.cli")

local app = cli.app({
    name = "notes",
    version = "1.2.0",
    description = "Keep notes",
    flags = {
        verbose = {short = "v", type = "boolean", help = "more output"},
        dir = {type = "string", default = "~/notes", env = "NOTES_DIR", help = "where notes live"},
    },
    commands = {
        add = {
            description = "Add a note",
            args = {{name = "text", type = "string", help = "the note"}},
            flags = {tag = {short = "t", type = "string", repeated = true}},
            run = function(ctx) … return 0 end,
        },
        list = {description = "List notes", run = function(ctx) … end},
    },
})
os.exit(app:run(arg))
```

| Part | Behavior |
|---|---|
| Flags | `--name value`, `--name=value`, `-n value`, `-abc` (booleans), `--no-name` (booleans), `--` ends flags; types `string`, `integer`, `number`, `boolean`, `enum` (`values`), `path`, lists (`repeated`); `required`, `default`, `env`; validated with `@std.schema` (or a schema given directly) |
| Arguments | Positional, typed, optional or variadic (`many = true`) |
| Commands | Nested; each with its flags and `run(ctx)`; `ctx.flags`, `ctx.args`, `ctx.app` |
| Help | `-h`/`--help` and `help <command>`: usage, description, commands, flags with defaults and environment variables, in luna's (zig-style) layout, wrapped to the terminal |
| Errors | `notes: unknown flag --verbos (did you mean --verbose?)`, exit code 2; values that fail their schema with the schema's message |
| `--version` | `name version` |

Interactive helpers (`@std.tty`; plain fallbacks when not a terminal):
`cli.input(prompt, opts)`, `cli.password(prompt)`, `cli.confirm(prompt,
default)`, `cli.select(prompt, choices)`, `cli.multiselect(prompt,
choices)`, `cli.spinner(text)` (`:update`, `:done`, `:fail`),
`cli.progress(total, opts)` (bar, rate, ETA), `cli.table(rows, opts)`
(`fmt.table`).

## Behavior

- `app:run(argv)` returns the exit code (0, the command's result, 1 for
  an error raised by a command, 2 for usage errors); it never calls
  `os.exit` itself.
- Help and errors go to stdout and stderr respectively; colors follow
  `@std.tty`.
- Spinners and progress bars draw only on a terminal; otherwise they
  print one line when done.

## Technical design

Pure Lua over `@std.tty`, `@std.fmt`, `@std.schema` and `@std.text`
(`similarity` for suggestions, `wrap` for help). Completion scripts
(bash, zsh, fish) are a later addition.

## Testing strategy

`tests/std/cli_test.lua`: parsing of every flag form and type, defaults,
environment fallbacks, nested commands, required and variadic
arguments, exit codes, the exact text of help and errors (suggestions),
prompts fed through a pipe (non-terminal path) and through a
pseudo-terminal helper (terminal path). Runs as a binary.

## Success criteria

1. A program equivalent to `luna`'s current command line (commands,
   flags, help) can be described with `cli.app` and gives the same help
   text layout.

## Decisions

1. Exit codes follow the BSD convention used by luna: 2 for usage
   errors.
