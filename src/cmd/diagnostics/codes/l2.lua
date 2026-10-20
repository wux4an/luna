-- L2xxx: suspicious lints (warn): code that is most likely wrong.
return {
    {
        code = "L2001", name = "need-check-nil", group = "suspicious",
        summary = "a value that may be nil used without a check",
        explain = [===[
The value's type includes nil (a function that returns `nil, message` on
failure, an optional field) and it is indexed or called as if it could
not be.

```lua
local fs = require("@std.fs")
local text = fs.read("a.txt")
print(text:upper())
```

```lua
local text = assert(fs.read("a.txt"))
print(text:upper())
```
]===],
    },
    {
        code = "L2002", name = "unbalanced-assignments", group = "suspicious",
        summary = "fewer values than variables in an assignment",
        explain = [===[
The variables without a value get nil: often a value forgotten.

```lua
local a, b = 1
```

```lua
local a, b = 1, 2
```
]===],
    },
    {
        code = "L2003", name = "redundant-value", group = "suspicious",
        summary = "more values than variables in an assignment",
        explain = [===[
The extra values are dropped.

```lua
local a = 1, 2
```

```lua
local a, b = 1, 2
```
]===],
    },
    {
        code = "L2004", name = "missing-return", group = "suspicious",
        summary = "a function annotated to return that can end without `return`",
        explain = [===[
`---@return` promises a value, and a path through the function reaches
its end without one.

```lua
---@return integer
local function sign(n) if n > 0 then return 1 end end
```

```lua
---@return integer
local function sign(n) if n > 0 then return 1 end return 0 end
```
]===],
    },
    {
        code = "L2005", name = "missing-return-value", group = "suspicious",
        summary = "a `return` with fewer values than annotated",
        explain = [===[
The annotation lists more return values than this `return` gives.

```lua
---@return integer, string
local function f() return 1 end
```

```lua
---@return integer, string
local function f() return 1, "one" end
```
]===],
    },
    {
        code = "L2006", name = "redundant-return-value", group = "suspicious",
        summary = "a `return` with more values than annotated",
        explain = [===[
The extra values are not part of the function's contract.

```lua
---@return integer
local function f() return 1, "one" end
```

```lua
---@return integer, string
local function f() return 1, "one" end
```
]===],
    },
    {
        code = "L2007", name = "newline-call", group = "suspicious",
        summary = "a line starting with `(` that continues the previous one",
        explain = [===[
Lua reads `f` and `(x)` on the next line as one call (5.1 refuses it,
E0107).

```lua
local f = g
(h or print)("hi")
```

```lua
local f = g;
(h or print)("hi")
```
]===],
    },
    {
        code = "L2008", name = "newfield-call", group = "suspicious",
        summary = "a table constructor read as a call of the previous line",
        explain = [===[
A `{` at the start of a line after an expression is a call with a table:
`f {x}`.

```lua
local t = f
{1, 2}
```

```lua
local t = f;
local list = {1, 2}
```
]===],
    },
    {
        code = "L2009", name = "ambiguity-1", group = "suspicious",
        summary = "`a or b == c` or `not a == b`: precedence that misleads",
        explain = [===[
`not` binds tighter than `==`, and `==` tighter than `or`: the code does
not group the way it reads.

```lua
if not count == 0 then end
```

```lua
if count ~= 0 then end
```
]===],
    },
    {
        code = "L2010", name = "different-requires", group = "suspicious",
        summary = "one file required under two names",
        explain = [===[
The same module is loaded twice (once per name), so it runs twice and
its state is split.

```lua
local a = require("lib.util")
local b = require("util")
```

```lua
local util = require("util")
```
]===],
    },
    {
        code = "L2011", name = "inject-field", group = "suspicious",
        summary = "a new field set on a value of a class that does not declare it",
        explain = [===[
The class (`---@class`) lists its fields; setting another one is usually
a misspelling of a declared one.

```lua
---@class Point
---@field x number
local p = {x = 1}
p.xx = 2
```

```lua
p.x = 2
```
]===],
    },
    {
        code = "L2012", name = "duplicate-set-field", group = "suspicious",
        summary = "a field (often a method) defined twice",
        explain = [===[
The second definition replaces the first.

```lua
function M.load() end
function M.load() end
```

```lua
function M.load() end
function M.reload() end
```
]===],
    },
    {
        code = "L2013", name = "discard-returns", group = "suspicious",
        summary = "the result of a `---@nodiscard` function is dropped",
        explain = [===[
The function says its result matters (`---@nodiscard`): dropping it
loses an error or a value.

```lua
---@nodiscard
local function open(p) return io.open(p) end
open("a.txt")
```

```lua
local file = assert(open("a.txt"))
```
]===],
    },
    {
        code = "L2014", name = "deprecated", group = "suspicious",
        summary = "a use of something marked `---@deprecated`",
        explain = [===[
The function or field is deprecated: it may go away; its annotation
names what replaces it.

```lua
local n = table.getn(list)
```

```lua
local n = #list
```
]===],
    },
    {
        code = "L2015", name = "invisible", group = "suspicious",
        summary = "a private or protected member used from outside",
        explain = [===[
The field is `---@private` or `---@protected` (or `---@package`): not
part of what others may use.

```lua
local conn = db:connect()
conn.socket:close()
```

```lua
conn:close()
```
]===],
    },
    {
        code = "L2016", name = "unreachable-code", group = "suspicious",
        summary = "code after a `return`, an `error` or an endless loop",
        explain = [===[
It can never run: a statement left after `return`, or code after
`error(...)`.

```lua
local function f()
    return 1
    print("never")
end
```

```lua
local function f()
    print("now")
    return 1
end
```
]===],
    },
    {
        code = "L2017", name = "code-after-break", group = "suspicious",
        summary = "code after `break` in the same block",
        explain = [===[
`break` leaves the loop; what follows it in the block never runs.

```lua
for _, x in ipairs(list) do
    break
    print(x)
end
```

```lua
for _, x in ipairs(list) do
    print(x)
    break
end
```
]===],
    },
    {
        code = "L2018", name = "missing-fields", group = "suspicious",
        summary = "a table of a class without its required fields",
        explain = [===[
The table is typed as a class (`---@type Point`) whose fields are not
optional, and some are missing.

```lua
---@class Point
---@field x number
---@field y number
---@type Point
local p = {x = 1}
```

```lua
---@type Point
local p = {x = 1, y = 2}
```
]===],
    },
    -- luna's own lints (src/luals/diagnostics/).
    {
        code = "L2050", name = "unchecked-result", group = "suspicious",
        summary = "the `nil, message, code` of an @std function is dropped",
        explain = [===[
@std functions that can fail return `nil, message, code`
(docs/specs/std-conventions.md) instead of raising. Called as a
statement, the failure goes unnoticed. Wrap it in `assert`, or check it.

```lua
local fs = require("@std.fs")
fs.write("out.txt", data)
```

```lua
assert(fs.write("out.txt", data))
local ok, err = fs.write("out.txt", data)
if not ok then print(err) end
```
]===],
    },
    {
        code = "L2051", name = "non-literal-require", group = "suspicious",
        summary = "a require of a value instead of a literal name",
        explain = [===[
`luna build` puts in a binary the modules required by literal names: one
required by a value is missing there and fails at run time (`luna build`
warns W0301). `luna run` finds it either way.

```lua
local name = "handlers." .. kind
local handler = require(name)
```

```lua
local handlers = {
    json = require("handlers.json"),
    text = require("handlers.text"),
}
local handler = handlers[kind]
```
]===],
    },
    {
        code = "L2052", name = "pcall-of-call", group = "suspicious",
        summary = "`pcall(f(x))`: the call runs before pcall",
        explain = [===[
`pcall(f(x))` calls `f` first and gives pcall its result: an error of
`f` is not caught. `pcall(f, x)` calls `f` inside pcall. Not reported
when the call returns a function.

```lua
local ok, value = pcall(json.decode(text))
```

```lua
local ok, value = pcall(json.decode, text)
```
]===],
    },
    {
        code = "L2053", name = "self-assignment", group = "suspicious",
        summary = "a variable or field assigned to itself",
        explain = [===[
`x = x` does nothing: another name was meant, or it is left over.

```lua
config.port = config.port
```

```lua
config.port = options.port
```
]===],
    },
    {
        code = "L2054", name = "format-extra-arguments", group = "suspicious",
        summary = "a literal format that gets more values than it takes",
        explain = [===[
`string.format` drops the values its format has no conversion for,
without an error: usually a conversion left out, or a value that went
to the wrong call. (Fewer values than conversions is L1053, an error.)

```lua
print(("%s has items"):format(name, #items))
```

```lua
print(("%s has %d items"):format(name, #items))
```
]===],
    },
}
