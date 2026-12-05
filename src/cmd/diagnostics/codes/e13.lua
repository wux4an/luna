-- E13xx: code without a file and the REPL (internals/specs/luna-repl.md).
return {
  {
    code = "E1301",
    name = "inline-code-missing",
    summary = "luna -e needs the code to run",
    explain = [===[
`luna -e` runs the code that follows it, like Python's `-c`: nothing came after the flag, so there is
nothing to run. The code is one argument (quote it, so that the shell keeps it whole); the arguments after
it are the program's, in `arg` and `...`, and `arg[0]` is `-e`.

```lua
-- shell: luna -e
```

Give the code: `luna -e 'print(1 + 1)'`. To run a file, use `luna run file.lua`.
]===],
  },
  {
    code = "E1302",
    name = "stdin-is-terminal",
    summary = "luna - reads a program from standard input, and it is a terminal",
    explain = [===[
`luna -` runs the program it reads from standard input, until the end of the input. When standard input is
a terminal there is no program to read, only a person who would have to end the input by hand.

```lua
-- shell: luna -
```

Pipe the program in (`echo 'print(1 + 1)' | luna -`, or `luna - < file.lua`), or give the code on the
command line with `luna -e 'print(1 + 1)'`. To type Lua and see the results as you go, start the REPL with
`luna repl` (or just `luna`, in a terminal).
]===],
  },
  {
    code = "W1301",
    name = "repl-history-unwritable",
    summary = "the REPL's history cannot be written: this session's entries are not kept",
    explain = [===[
The REPL keeps what you type in `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`), one entry
at a time as you go. The file or its directory cannot be written (a read-only disk, a file that is
in the way, a directory that belongs to somebody else), so this session's entries stay in memory and are
lost when it ends. luna says so once and goes on.

```lua
-- shell: chmod -w ~/.local/state/luna && luna repl
```

Make the directory writable, or point `XDG_STATE_HOME` to one that is. The REPL never stops because of its
history.
]===],
  },
  {
    code = "E1303",
    name = "repl-argument-missing",
    summary = "a REPL command needs an argument",
    explain = [===[
`:doc` shows the documentation of a name and `:load` runs a file, so each needs what to work on. Nothing
followed the command.

```lua
-- in the REPL: :load
```

Give it: `:doc @std.fs.read`, `:load setup.lua`. `:help` lists the commands.
]===],
  },
  {
    code = "E1304",
    name = "repl-file-unreadable",
    summary = "the file of :load cannot be read",
    explain = [===[
`:load <file>` reads the file from the directory the REPL was started in. It does not exist or cannot be
read, so nothing ran.

```lua
-- in the REPL: :load missing.lua
```

Check the path (it is relative to where you started `luna repl`) and the file's permissions.
]===],
  },
  {
    code = "W1302",
    name = "repl-native-modules",
    summary = "the project's native modules cannot be required in the REPL",
    explain = [===[
The project's `build.lua` makes modules written in C. luna links such modules into a program and loads no
shared object, so a REPL (a program that does not know them) cannot `require` them. luna says so once, at
the start, and goes on: everything else of the project is there.

```lua
-- build.lua: build.native("fast", { ... })
```

To use a native module, run the code in a program that links it: `luna run`, `luna test` or `luna build`.
]===],
  },
}
