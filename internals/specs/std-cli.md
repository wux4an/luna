# Spec: `@std.cli`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-cli`, decision 3). Designed with the user against Typer, Cobra,
Bunli and Cliffy (what each does well, what to leave out).

## Objective

Command-line programs that are easy to read and to write, typed for
LuaLS without annotations: flags and arguments, commands as values that
can live in their own files, generated help, errors with suggestions,
values from the environment and config files, hooks, shell completions
and docs; and the interactive parts (prompts, spinners, progress bars,
tables). luna's own CLI will be rebuilt on it.

## API

```lua
local cli = require("@std.cli")

local app = cli.app("notes", "Keep notes in plain files.", {version = "1.2.0"})

app:flags {                                     -- every command has them
    dir     = cli.path("--dir", "where notes live", {default = "~/notes", env = "NOTES_DIR"}),
    verbose = cli.count("-v, --verbose", "more output"),
}

app:command("add <text>", "Add a note", {
    tag = cli.strings("-t, --tag", "a tag"),
}, function(ctx)
    ctx:print("added %q (%d tags)", ctx.args.text, #ctx.flags.tag)   -- LuaLS: tag is string[]
end):arg("text", "the note")

app:command("list", "List notes", {
    limit = cli.int("--limit", "how many", {default = 20, min = 1}),
}, function(ctx) … end):alias("ls")

local remote = app:group("remote", "Manage remotes")
remote:command("add <name> <url>", "Add a remote", function(ctx) … end)

app:add(require("commands.sync"))               -- a command made in another file

os.exit(app:run())
```

| Part | API |
|---|---|
| Programs | `cli.app(name, description, {version, config, completion})`; `cli.run(usage, description, flags?, fn)` for a program of one command |
| Commands | `cli.command(usage, description, flags?, fn)` and `cli.group(name, description)` are values; `group:add(...)`, `group:command(...)`, `group:group(...)`, `group:flags{...}` (persistent) |
| Usage line | `"add <text> [more]..."`: `<x>` required, `[x]` optional, `x...` many (last only), `<x:int>` a type (`string int number path file dir duration`), `<x:a\|b>` choices |
| Flags | `cli.flag` (boolean, `--no-x`), `cli.count` (`-vvv`), `cli.string`, `cli.int`, `cli.number` (`min`, `max`), `cli.path`, `cli.file`, `cli.dir`, `cli.duration`, `cli.choice`, `cli.strings`/`ints`/`paths` (repeatable), `cli.value(names, help, parse)` (own type); options `default`, `env`, `required`, `prompt`, `secret`, `hidden`, `deprecated`, `placeholder`, `complete`, `inherit` (`false`: the flag of a group or app is not one of its commands') |
| Command methods | `:alias`, `:hidden`, `:deprecated(msg)`, `:example(line, desc?)`, `:section(title)` (the heading as written), `:epilog(text)`, `:env(name, help)`, `:arg(name, help)`, `:complete(arg, list\|fn)`, `:exclusive`, `:together`, `:one_required`, `:check(fn)`, `:before(fn)`, `:after(fn)`, `:passthrough()` |
| Context | `ctx.flags`, `ctx.args`, `ctx.rest`, `ctx.command`, `ctx.app`; `ctx:print(fmt, ...)`, `ctx:write(...)`, `ctx:error(fmt, ...)`, `ctx:usage_error(fmt, ...)`, `ctx:exit(code)`, `ctx:source(key)`, `ctx:help()` |
| App | `app:run(argv?)` → exit code; `app:test(argv, {env, width})` → `{code, stdout, stderr}`; `app:help(path?)`; `app:completion(shell)`; `app:docs("markdown"\|"man")` |
| Low level | `cli.tokens(argv)`, `cli.parse(argv, flags, usage?)` → `{flags, args}` or `nil, {kind, message, suggestion}` |
| Prompts | `cli.prompt.input`, `secret` (`confirm`), `confirm`, `number`, `list`, `toggle`, `select`, `multiselect` |
| Output | `cli.spinner(text)`, `cli.progress(total, opts)`, `cli.table(rows, opts)` |
| Themes | `cli.app(..., {theme = {role = spec}})` over the default theme (the Go prototype's look); `theme = false` turns colors off. Roles: `usage`, `heading`, `options`, `examples`, `command`, `flag`, `description`, `env`, `error` |

## Behavior

- Values come in layers: command line > environment > config files >
  default > prompt (only on a terminal, for flags with `prompt`).
  `ctx:source(key)` says which.
- Config files (`config` in `cli.app`): TOML or JSON by extension, read
  in order (later ones win, missing ones skipped); top-level keys are the
  app's flags, a table named after a command or group holds its flags
  (`[remote.add]`). Unknown keys are errors. `--config <file>` replaces
  the list.
- `app:run` returns the exit code and never exits: 0, what the command
  returned (`false` is 1), 1 for an error raised (or `ctx:error`), 2 for
  a usage error, 130 for a prompt cancelled with Ctrl-C.
- Usage errors: `<command path>: <message>` and `Run '<command path>
  --help' for usage.` on stderr. `-h`/`--help` wins over a mistake next
  to it. A group run without a command prints its help on stderr (code 2).
- Help (stdout): usage line, description, aliases, commands by section
  (plus `completion` and `help`), arguments, options, global options
  (the inherited ones), examples; wrapped to the terminal (40–100
  columns).
- Hooks run outer to inner (`before`), then the command, then inner to
  outer (`after`, with the exit code, also after a failure).
- `<app> completion bash|zsh|fish` prints a script that calls `<app>
  __complete <words>`; the program answers with candidates (commands,
  flags, choices, `complete` functions) and a directive for paths.
- Prompts, spinners and progress write to stderr; without a terminal
  prompts read lines and fail with `invalid` instead of asking again.

## Technical design

Pure Lua over `@std.tty`, `@std.text`, `@std.fmt`, `@std.time`, `@std.fs`,
`@std.env`, `@std.toml` and `@std.json`. One tree of nodes (groups and
commands); parsing, help, completion and docs all walk it. A binary that
uses `@std.cli` is about 800 KB.

## Testing strategy

`tests/std/cli_test.lua`: every flag form and type, layers (env, config
files in TOML and JSON, `--config`), required/deprecated/hidden flags,
groups and aliases, commands from another file, exit codes and context
methods, hooks order (also on failure), flag groups and checks,
passthrough, definition mistakes, exact help text (root and command,
wrapped), version, completion candidates and scripts, docs, the low
level, `cli.run`, prompts through a pipe, and on a pseudo-terminal
(select, multiselect, secret, toggle, a flag that prompts). The scripts
were also checked by hand in bash, zsh and fish. Runs as a binary on the
three targets.

## Success criteria

1. A program equivalent to `luna`'s current command line (commands,
   flags, help) can be described with `cli.app` and gives the same help
   text layout.
2. LuaLS knows the type of every `ctx.flags` field from the flags table,
   with no annotation by the user (checked with lua-language-server 3.15).

## Decisions

1. Exit codes follow the BSD convention used by luna: 2 for usage
   errors.

### Taken with the user (design review)

2. **Typed constructors in a table, next to the handler.** A flag's
   constructor (`cli.int`, `cli.strings`…) is annotated with the type of
   the value it gives; the command's signature is generic over the flags
   table, so `ctx.flags` is typed. A chained builder (`:flag("…")`)
   reads well but LuaLS cannot follow it, and a fully declarative table
   was too verbose.
3. **Commands are values** (Cobra's `AddCommand`): `cli.command` and
   `cli.group` build them anywhere (a file can return one) and
   `group:add` puts them in the tree; `group:command` does both.
4. **The handler takes the context** (`run(ctx)`, Cobra-like):
   `ctx.flags`, `ctx.args` and the methods.
5. **Config files are built in** (`config` option), the easiest for the
   program's users; no second framework.
6. **Completions and docs now**, from the tree.
7. **Hooks `before`/`after`**, no plugin system.
8. **Prompts under `cli.prompt`**, so they are listed together.

### Taken during implementation

9. The usage line holds the arguments (`"add <text>"`): the command
   reads like its help. Argument help is added with `:arg(name, help)`.
10. `ctx.flags` holds the flags of the command and of the groups above
    it; LuaLS types the command's own (the inherited ones are `any`).
11. Suggestions follow Cobra: at most 2 edits away on the names, or a
    name the word starts.
12. Completion is answered by the program (`__complete`), so the three
    shell scripts are small and the same logic serves all of them.
13. `app:test` overlays `env` on the real environment and is never
    interactive; `~` in paths uses the real home.
14. `-h`, `-V`, `--help` and `--version` are only taken when no flag of
    the program uses those names.
15. **Themes** (for luna's own CLI): help and errors are painted per role
    after the layout, so colors never change it; the default theme is the
    Go prototype's look, and colors follow `@std.tty`'s policy (stdout for
    help, stderr for errors). `app:test{colors = depth}` checks them.
16. `:section(title)` takes the heading as written (luna's "Drop-in
    tools"), and `:epilog(text)` closes the help.
17. `ctx:usage_error` gives a command that reads some arguments itself
    (`passthrough`, like `luna run`) the parser's usage errors (code 2).
    Command names may contain `+` (`c++`).
18. **The help reads top to bottom as the user asked**: the description
    first, then the usage line; a section's heading sits right on its
    content (no blank line), sections are separated by one.
19. **`:env(name, help)`** documents an environment variable in an
    "Environment variables" section (names in the `env` role: magenta
    bold) and in the man page's ENVIRONMENT; a flag's own `env` stays on
    the flag.
