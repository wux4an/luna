-- L8xxx: doc (luna doc's lints, internals/specs/luna-doc.md). L80xx come from
-- luna doc's model and its doctests (`model = true`: luna runs them, LuaLS
-- never sees them); L8050+ are luna's LuaLS diagnostics
-- (src/luals/diagnostics/), so luna lint and the editor have them too.
-- `level` overrides the group's default where a lint differs.
return {
  {
    code = "L8001",
    name = "broken-doc-link",
    group = "doc",
    model = true,
    summary = "an intra-doc link names nothing the docs know",
    explain = [===[
`` [`name`] `` in a doc comment links to that item. It is looked up from
the item's module, then in the project, then in @std; this one names
nothing there, so the page shows it as code without a link.

```lua
--- Greets in [`greet.helo`]'s language.
function greet.hi(name) end
```

Name the item as `require` and the code name it:

```lua
--- Greets in [`greet.hello`]'s language.
function greet.hi(name) end
```
]===],
  },
  {
    code = "L8002",
    name = "doctest-failed",
    group = "doc",
    model = true,
    level = "deny",
    summary = "an example of the docs raises or its --> does not hold",
    explain = [===[
Every ```` ```lua ```` block of the docs runs as a test (`luna test`,
`luna doc --check`). This one raised, or a value after `-->` is not what
the code gives.

```lua
--- ```lua
--- greet.hello("Ada") --> "Hi, Ada!"
--- ```
function greet.hello(name) return "Hello, " .. name .. "!" end
```

Correct the example (`luna doc --fix` writes the values the code gives),
or the code:

```lua
--- ```lua
--- greet.hello("Ada") --> "Hello, Ada!"
--- ```
function greet.hello(name) return "Hello, " .. name .. "!" end
```

At `allow`, the doctests do not run.
]===],
  },
  {
    code = "L8003",
    name = "private-doc-link",
    group = "doc",
    model = true,
    summary = "the docs of a public item link to a private one",
    explain = [===[
A private item has no page on the site (unless `--private`), so a public
item's link to it leads nowhere a reader can follow.

```lua
--- Parses with [`parser._scan`].
function parser.parse(text) end
```

Link to something public, or say it in words:

```lua
--- Parses the text, token by token.
function parser.parse(text) end
```
]===],
  },
  {
    code = "L8004",
    name = "topics-unknown-item",
    group = "doc",
    model = true,
    summary = "a module's Topics list an item it does not have",
    explain = [===[
Under `# Topics`, each `##` group lists items of the module with
`` [`name`] ``; this name is not one of the module's items.

```lua
-- # Topics
-- ## Reading
-- - [`reed`]
```

List the item by its name:

```lua
-- # Topics
-- ## Reading
-- - [`read`]
```
]===],
  },
  {
    code = "L8050",
    name = "missing-doc",
    group = "doc",
    level = "allow",
    summary = "a public item of a module without docs",
    explain = [===[
A function or value that a module returns, with no comment: its page
has a name and nothing else.

```lua
local greet = {}
function greet.hello(name) return "Hello, " .. name end
return greet
```

Say what it does, in a `---` comment above it:

```lua
local greet = {}
--- Greets someone by name.
function greet.hello(name) return "Hello, " .. name end
return greet
```
]===],
  },
  {
    code = "L8051",
    name = "missing-param-type",
    group = "doc",
    level = "allow",
    summary = "a public function's parameter without a ---@param type",
    explain = [===[
The docs, the editor and the type checks know a parameter's type from
its `---@param`. `luna doc --annotate` (and `luna lint --fix`) writes the
type LuaLS infers, when it infers one.

```lua
function greet.hello(name, times) end
```

```lua
---@param name string
---@param times integer
function greet.hello(name, times) end
```
]===],
  },
  {
    code = "L8052",
    name = "missing-return-doc",
    group = "doc",
    level = "allow",
    summary = "a public function that returns values without ---@return",
    explain = [===[
A function that returns something says what, with `---@return`.
`luna doc --annotate` (and `luna lint --fix`) writes the type LuaLS
infers, when it infers one.

```lua
function greet.hello(name) return "Hello, " .. name end
```

```lua
---@return string
function greet.hello(name) return "Hello, " .. name end
```
]===],
  },
  {
    code = "L8053",
    name = "bare-url",
    group = "doc",
    level = "allow",
    summary = "a URL in the docs that is not a link",
    explain = [===[
CommonMark makes a link of `<https://…>` or `[text](https://…)`; a bare
URL stays text on the site.

```lua
--- See https://www.lua.org/manual/5.1/ for the details.
function m.f() end
```

```lua
--- See <https://www.lua.org/manual/5.1/> for the details.
function m.f() end
```
]===],
  },
  {
    code = "L8054",
    name = "unknown-doc-section",
    group = "doc",
    level = "allow",
    summary = "a heading in an item's docs that is not one of the sections",
    explain = [===[
An item's docs have the sections `# Examples`, `# Errors`, `# Raises`
and `# Notes`; another heading is probably one of them misspelt.

```lua
--- Reads a file.
---
--- # Example
function m.read(path) end
```

```lua
--- Reads a file.
---
--- # Examples
function m.read(path) end
```
]===],
  },
  {
    code = "L8055",
    name = "missing-example",
    group = "doc",
    level = "allow",
    summary = "a public function whose docs have no example",
    explain = [===[
An example shows how a function is called, and it is checked: every
```` ```lua ```` block runs as a doctest.

```lua
--- Greets someone by name.
function greet.hello(name) end
```

```lua
--- Greets someone by name.
---
--- ```lua
--- greet.hello("Ada") --> "Hello, Ada!"
--- ```
function greet.hello(name) end
```
]===],
  },
}
