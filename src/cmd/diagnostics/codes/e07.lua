-- E07xx: the command line (usage errors, exit code 2).
return {
  {
    code = "E0701",
    name = "unknown-flag",
    summary = "a flag the command does not have",
    explain = [===[
The command has no such flag; the message suggests the closest one, and
`--help` lists them all.

```lua
-- luna build --optimise size app.lua
```

Use the flag's name:

```lua
-- luna build --optimize size app.lua
```
]===],
  },
  {
    code = "E0702",
    name = "unknown-command",
    summary = "a command luna does not have",
    explain = [===[
`luna` has no such command; the message suggests the closest one, and
`luna --help` lists them all.

```lua
-- luna bulid app.lua
```

```lua
-- luna build app.lua
```
]===],
  },
  {
    code = "E0703",
    name = "missing-argument",
    summary = "a command's argument is missing",
    explain = [===[
The command needs an argument that was not given (the usage line shows
`<name>` for required ones).

```lua
-- luna --explain
```

```lua
-- luna --explain E0703
```
]===],
  },
  {
    code = "E0704",
    name = "missing-value",
    summary = "a flag that takes a value was given none",
    explain = [===[
A flag like `-o <path>` or `--target <target>` needs a value after it
(or after `=`).

```lua
-- luna build app.lua -o
```

```lua
-- luna build app.lua -o dist/app
```
]===],
  },
  {
    code = "E0705",
    name = "invalid-flag-value",
    summary = "a flag or an argument with a value of the wrong kind",
    explain = [===[
The value does not fit: a number where a number is expected, one of the
listed choices, an existing file.

```lua
-- luna test -j many
```

```lua
-- luna test -j 4
```
]===],
  },
  {
    code = "E0706",
    name = "flags-conflict",
    summary = "flags that cannot go together, or one that needs another",
    explain = [===[
Some flags exclude each other (`--bench` and `--watch` of `luna test`),
and some need another (`--clear` only means something with `--watch`).

```lua
-- luna run --clear app.lua
```

```lua
-- luna run --watch --clear app.lua
```
]===],
  },
  {
    code = "E0707",
    name = "missing-flag",
    summary = "a required flag was not given",
    explain = [===[
The command needs this flag (from the command line, the environment or a
config file, as its help says).

```lua
-- tool deploy
```

```lua
-- tool deploy --env production
```
]===],
  },
  {
    code = "E0708",
    name = "unexpected-argument",
    summary = "more arguments than the command takes",
    explain = [===[
The command took all its arguments and one is left over: often a value
meant for a flag, or a path with a space that needs quotes.

```lua
-- luna init my app
```

```lua
-- luna init "my app" --name my-app
```
]===],
  },
  {
    code = "E0709",
    name = "config-file",
    summary = "a configuration file a program reads is wrong",
    explain = [===[
A program built with @std.cli can read its flags from a config file
(TOML or JSON); this one has a syntax error or an unknown key, named in
the message.

```lua
-- tool --config tool.toml   (with a key `prot = 80`)
```

Fix the file (keys are the flags' names):

```lua
-- port = 80
```
]===],
  },
  {
    code = "E0710",
    name = "missing-command",
    summary = "a group of commands was run without one",
    explain = [===[
The name is a group: it needs one of its commands, listed after the
message.

```lua
-- tool remote
```

```lua
-- tool remote add origin
```
]===],
  },
  {
    code = "E0711",
    name = "unknown-doc-name",
    summary = "luna doc was asked for a name that nothing documents",
    explain = [===[
`luna doc <name>` looks the name up in the project's modules, then in
@std: a module (`greet`), a function or value of one (`greet.hello`), a
type (`User`) or a method (`User:greeting`). Nothing has that name; the
message names the nearest one when there is one.

```lua
-- luna doc greet.helo
```

Ask for the name as `require` gives it, or as it is written in the code:

```lua
-- luna doc greet.hello
```
]===],
  },
  {
    code = "E0712",
    name = "doc-needs-project",
    summary = "luna doc --check or --fix outside a project",
    explain = [===[
The doctests run in a project, as `luna test` runs its tests: the
examples `require` the project's modules. There is no `Luna.toml` in
this directory or above it.

```lua
-- cd /tmp && luna doc --check
```

Run it in the project, or create one with `luna init`:

```lua
-- cd greeter && luna doc --check
```
]===],
  },
  {
    code = "E0713",
    name = "doc-serve-no-port",
    summary = "luna doc --serve found no free port to listen on",
    explain = [===[
`luna doc --serve` listens on `localhost`, on `--port` (4242 by default)
or the next free one of the 20 after it; every one of them is taken, or
listening was refused.

```lua
-- luna doc --serve --port 8000
```

Stop what holds those ports, or start from another one:

```lua
-- luna doc --serve --port 9000
```
]===],
  },
  {
    code = "E0714",
    name = "orphan-translation",
    summary = "a translated guide whose original does not exist",
    explain = [===[
A guide `<name>.<lang>.md` (`docs/start/hello.es.md`) is the translation
of `<name>.md`, where `<lang>` is one of luna's languages (`en`, `es`,
`pt`, `fr`, `it`, `ro`, `ca`). Without the original there is nothing to
translate, and the site would have no page for it. A translation into
the site's own language (`[doc] language`) is an error too: the
originals are written in that language.

```lua
-- docs/start/hello.es.md   (and no docs/start/hello.md)
```

Write the original first, then its translation next to it. A file such
as `v1.2.md` is no translation: `2` is not a language.

```lua
-- docs/start/hello.md
-- docs/start/hello.es.md
```
]===],
  },
}
