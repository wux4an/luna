-- E09xx: luna fmt (docs/specs/luna-fmt.md); W09xx its warnings.
return {
    {
        code = "E0901", name = "unformattable",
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
        code = "E0902", name = "format-breaks-code",
        summary = "the formatted text would not compile: the file is left as it was",
        explain = [===[
luna compiles every result before it writes it; this one would not
compile though the file did, so the formatter got it wrong and the file
is untouched. Report it, with the file: it is luna's bug. Meanwhile
`[fmt] exclude` keeps the file out.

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
        code = "E0903", name = "format-unstable",
        summary = "formatting the file again kept changing it: the file is left as it was",
        explain = [===[
luna formats a file until the text stops changing (one pass of the
formatter is not always enough); this file did not settle in 10 passes,
so it is untouched. Report it, with the file: it is luna's bug. Meanwhile
`[fmt] exclude` keeps the file out.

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
        code = "W0901", name = "editorconfig-differs",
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
}
