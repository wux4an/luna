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
}
