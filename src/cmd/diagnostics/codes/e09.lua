-- E09xx: luna fmt (internals/specs/luna-fmt.md); W09xx its warnings.
return {
  {
    code = "E0901",
    name = "unformattable",
    summary = "luna fmt cannot read a file: it does not parse",
    explain = [===[
The formatter reads the code before it writes it again: a file with a
syntax error is left as it is (the other files are formatted). `luna run`
or `luna lint` names the error.

```lua
local x = = 1
```

```lua
local x = 1
```
]===],
  },
  {
    code = "E0902",
    name = "format-breaks-code",
    summary = "formatted, the file would not compile or would do something else: it is left as it was",
    explain = [===[
luna compiles the file and the formatted text and compares what they do
(their bytecode, line numbers aside) before it writes anything; here they
differ, so the file is untouched. An option can cause it
(`space_around_math_operator = false` would turn `a - -b` into the
comment `a --b`), or the formatter can get a case wrong (spaces at the
end of a line inside a `[[long string]]`). Change the option or the
code, or keep the file out with `[fmt] exclude`.

```lua
-- Luna.toml: [fmt] space_around_math_operator = false
local d = a - -b
```

```lua
local d = a - (-b)
```
]===],
  },
  {
    code = "E0903",
    name = "format-unstable",
    summary = "formatting the file again kept changing it: the file is left as it was",
    explain = [===[
luna formats a file until the text stops changing (one pass of the
formatter is not always enough); this file did not settle in 10 passes,
so it is untouched. Report it, with the file; meanwhile `[fmt] exclude`
keeps the file out.

```lua
-- the file stays as written
```

```toml
[fmt]
exclude = ["src/odd.lua"]
```
]===],
  },
  {
    code = "E0904",
    name = "fmt-needs-project",
    summary = "luna fmt without paths, outside a project",
    explain = [===[
`luna fmt` with no paths formats the project, which is found by its
`Luna.toml` here or in a directory above. Outside a project it works
only on what is named: files, directories or `-` for stdin.

```lua
-- luna fmt   (in a directory with no Luna.toml above it)
```

Name what to format, or create a project with `luna init`:

```lua
-- luna fmt src/ main.lua
```
]===],
  },
  {
    code = "W0901",
    name = "editorconfig-differs",
    summary = "an .editorconfig luna did not write says another style",
    explain = [===[
luna writes `.editorconfig` from `Luna.toml`'s `[fmt]` so editors format
as `luna fmt` does, but this project has one of its own (without luna's
header), and some of its Lua keys differ: editors may undo what
`luna fmt` writes. Put the style in `[fmt]` and remove the file (luna
writes its own), or make its keys agree.

```lua
-- .editorconfig (not luna's):  [*.lua] indent_size = 4
-- Luna.toml:                   [fmt] nothing (2 spaces)
```

```lua
-- Luna.toml:  [fmt] indent_size = 4   (and luna writes .editorconfig)
```
]===],
  },
  {
    code = "W0902",
    name = "changed-while-formatting",
    summary = "a file changed between luna reading it and writing it: it is left as it is",
    explain = [===[
luna writes a formatted file only if it still holds what luna read: here
it changed in between (an editor saved it), and writing would lose that
change. Run `luna fmt` again.

```lua
-- luna fmt   (while the editor saves src/main.lua)
```

```lua
-- luna fmt   (again, once the file is saved)
```
]===],
  },
}
