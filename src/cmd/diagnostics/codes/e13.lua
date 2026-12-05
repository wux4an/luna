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
}
