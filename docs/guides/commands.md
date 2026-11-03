---
title: Write a command-line app
order: 140
---

# Write a command-line app

[`@std.cli`] builds a command-line program from a usage line and a few flags. It writes the help, checks the arguments and reports a usage error with exit code `2`. This guide starts with one command, adds subcommands, and then reads flags with a function.

## Write a program with one command

[`cli.run`] runs a program that does one thing. Its usage line names the arguments, and each flag is a value that the function reads from `ctx.flags`:

```lua no-run
local cli = require("@std.cli")

os.exit(cli.run("greet <name>", "Say hello", {
  loud = cli.flag("--loud", "shout"),
}, function(ctx)
  ctx:print(ctx.flags.loud and "HELLO %s!" or "Hello %s", ctx.args.name)
end))
```

Run the program with `--help` to see its usage:

```sh
luna run greet.lua --help
```

```text
Say hello

Usage: greet [options] <name>

Options:
  --loud      shout
  -h, --help  show this help
```

Pass the arguments and the flags after the script name:

```sh
luna run greet.lua Ada --loud
```

```text
HELLO Ada!
```

## Add subcommands

[`cli.app`] makes a program with several commands. Each `app:command` call adds one command, with its usage line, its description and its function:

```lua no-run
local cli = require("@std.cli")

local app = cli.app("notes", "Keep notes in plain files.", { version = "1.2.0" })

app:command("add <text>", "Add a note", {
  tag = cli.strings("-t, --tag", "a tag"),
}, function(ctx)
  ctx:print("added %q with %d tag(s)", ctx.args.text, #ctx.flags.tag)
end)

app:command("list", "List the notes", {}, function(ctx)
  ctx:print("no notes yet")
end)

os.exit(app:run())
```

The help lists the commands, and the program adds two more: `completion` and `help`:

```sh
luna run notes.lua --help
```

```text
Keep notes in plain files.

Usage: notes <command> [options]

Commands:
  add          Add a note
  list         List the notes
  completion   Print a shell completion script (bash, zsh, fish)
  help         Show the help of a command

Options:
  -h, --help     show this help
  -V, --version  show the version
```

A command runs with its arguments. The `-t` flag may be repeated, and each value goes into the list `ctx.flags.tag`:

```sh
luna run notes.lua add "buy milk" -t home -t shop
```

```text
added "buy milk" with 2 tag(s)
```

## Read the arguments without a program

[`cli.parse`] reads a list of arguments and returns the flags and the arguments. It does not print help and it does not exit. Use it when a program needs its own handling of errors. The result is `nil` and an error when an argument is wrong:

```lua
local cli = require("@std.cli")

local result, problem = cli.parse({ "-j", "4", "input.txt" }, {
  jobs = cli.int("-j, --jobs", "parallel jobs", { default = 1 }),
}, "<input>")

result.flags.jobs --> 4
result.args.input --> "input.txt"
```

## Check the values of a flag

Each flag type checks its value. [`cli.int`] takes `min` and `max`, and it rejects a value outside them. [`cli.file`] and [`cli.dir`] check that the path exists. [`cli.choice`] lists the allowed values in the help and suggests one on a typo.

```lua no-run
local cli = require("@std.cli")

local port = cli.int("-p, --port", "port to listen on", { default = 8080, min = 1, max = 65535 })
local mode = cli.choice("--mode", "how to run", { "fast", "safe" })
```

## What can go wrong

Usage errors print a message, the hint and exit with `2`. The program never runs its function when the arguments are wrong.

```text
greet: missing argument <name>
Run 'greet --help' for usage.
```

A flag that the program does not know gives the same exit code:

```text
greet: unknown flag --quite
Run 'greet --help' for usage.
```

A typo in a command name gets a suggestion, such as `did you mean 'list'?`:

```text
notes: unknown command 'lisst' (did you mean 'list'?)
Run 'notes --help' for usage.
```

## See also

- [`@std.cli`]: every flag type and the options of each function.
- [Restart on every save](watch.md): how to run a program while you change it.
