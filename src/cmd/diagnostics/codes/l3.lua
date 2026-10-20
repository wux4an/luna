-- L3xxx: style (warn), L4xxx: complexity (warn), L5xxx: perf (warn),
-- L6xxx: pedantic (allow).
-- `level` overrides the group's default where a lint differs.
return {
    {
        code = "L3001", name = "unused-local", group = "style",
        summary = "a local that is never read",
        explain = [===[
The variable is set and never used: dead code, or a name used where
another was meant. Name it `_` or `_name` when it must stay (a value in
a multiple assignment).

```lua
local count = 0
local name, rest = parse(line)
print(name)
```

```lua
local name, _rest = parse(line)
print(name)
```
]===],
    },
    {
        code = "L3002", name = "unused-function", group = "style",
        summary = "a local function that is never called",
        explain = [===[
Nothing calls it: dead code, or the call uses another name.

```lua
local function helper() end
```

```lua
-- remove it, or call it
```
]===],
    },
    {
        code = "L3003", name = "unused-label", group = "style",
        summary = "a label no `goto` jumps to",
        explain = [===[
A `::label::` without its `goto` (Lua 5.2+ syntax).

```lua
::continue::
```

```lua
-- remove the label
```
]===],
    },
    {
        code = "L3004", name = "unused-vararg", group = "style",
        summary = "a function takes `...` and never uses them",
        explain = [===[
The function declares variable arguments it never reads.

```lua
local function log(msg, ...) print(msg) end
```

```lua
local function log(msg) print(msg) end
```
]===],
    },
    {
        code = "L3005", name = "redefined-local", group = "style",
        summary = "a local declared again in the same scope",
        explain = [===[
`local x` twice in one block hides the first: often meant as an
assignment.

```lua
local total = 0
local total = total + 1
```

```lua
local total = 0
total = total + 1
```
]===],
    },
    {
        code = "L3006", name = "empty-block", group = "style",
        summary = "an empty `if`, loop or `do` block",
        explain = [===[
An empty block does nothing: unfinished code, or a condition left
behind.

```lua
if ready then end
```

```lua
if ready then start() end
```
]===],
    },
    {
        code = "L3007", name = "redundant-return", group = "style",
        summary = "a `return` with nothing at the end of a function",
        explain = [===[
A function returns by itself at its end.

```lua
local function f() print(1) return end
```

```lua
local function f() print(1) end
```
]===],
    },
    {
        code = "L3008", name = "lowercase-global", group = "style",
        summary = "a global with a lowercase name: usually a missing `local`",
        explain = [===[
Setting `count = 0` without `local` makes a global every file shares.
luna's modules return a table; they need no globals.

```lua
count = 0
```

```lua
local count = 0
```
]===],
    },
    {
        code = "L3009", name = "trailing-space", group = "style", level = "allow",
        summary = "spaces at the end of a line (luna fmt removes them)",
        explain = [===[
Layout is `luna fmt`'s: this lint is off by default.

```lua
local x = 1
```

```lua
local x = 1
```
]===],
    },
    {
        code = "L4001", name = "unnecessary-assert", group = "complexity",
        retired = "LuaLS 3.19 does not have this diagnostic (it is commented out of its list)",
        summary = "an `assert` of a value that cannot be false or nil",
        explain = [===[
The checker knows the value is always truthy: the `assert` checks
nothing.

```lua
local t = assert({})
```

```lua
local t = {}
```
]===],
    },
    {
        code = "L4002", name = "cast-local-type", group = "complexity",
        summary = "a local gets a value of another type than it started with",
        explain = [===[
A variable that changes type midway is hard to follow (and to check);
use a second variable.

```lua
local id = "42"
id = tonumber(id)
```

```lua
local text = "42"
local id = tonumber(text)
```
]===],
    },
    {
        code = "L6001", name = "no-unknown", group = "pedantic",
        summary = "a variable whose type the checker cannot infer",
        explain = [===[
Strict typing: every value should have a known type (annotate it).

```lua
local value = read()
```

```lua
---@type string
local value = read()
```
]===],
    },
    {
        code = "L6002", name = "global-element", group = "pedantic",
        summary = "any global set in a file",
        explain = [===[
A stricter `lowercase-global`: no globals at all.

```lua
VERSION = "1.0"
```

```lua
local VERSION = "1.0"
```
]===],
    },
    {
        code = "L6003", name = "undefined-env-child", group = "pedantic",
        summary = "a global read in an environment that does not define it",
        explain = [===[
A function with a custom environment (`setfenv`) reads a name that
environment does not have.

```lua
local env = {}
setfenv(f, env) -- f reads print
```

```lua
local env = {print = print}
setfenv(f, env)
```
]===],
    },
    {
        code = "L6004", name = "await-in-sync", group = "pedantic",
        summary = "a waiting call in a function not marked `---@async`",
        explain = [===[
Strict async annotations: a function that calls an `---@async` one is
itself async.

```lua
local function load() fetch() end -- fetch is ---@async
```

```lua
---@async
local function load() fetch() end
```
]===],
    },
    {
        code = "L6005", name = "spell-check", group = "pedantic",
        summary = "a misspelled word in a name or a string",
        explain = [===[
A dictionary check of identifiers and strings.

```lua
local recieve = 1
```

```lua
local receive = 1
```
]===],
    },
    {
        code = "L6006", name = "name-style-check", group = "pedantic",
        summary = "a name that does not follow the naming style",
        explain = [===[
Names in snake_case (luna's style for locals and functions).

```lua
local myValue = 1
```

```lua
local my_value = 1
```
]===],
    },
    {
        code = "L6007", name = "codestyle-check", group = "pedantic",
        summary = "code not in the formatter's style",
        explain = [===[
What `luna fmt` would change, reported instead of fixed.

```lua
local x=1
```

```lua
local x = 1
```
]===],
    },
    {
        code = "L6008", name = "missing-global-doc", group = "pedantic",
        summary = "a global function without annotations",
        explain = [===[
Every global function documents its parameters and returns.

```lua
function greet(name) end
```

```lua
---@param name string
function greet(name) end
```
]===],
    },
    {
        code = "L6009", name = "missing-local-export-doc", group = "pedantic",
        summary = "an exported function of a module without annotations",
        explain = [===[
Functions a module returns document their parameters and returns
(luna's convention for @std).

```lua
local M = {}
function M.add(a, b) return a + b end
return M
```

```lua
---@param a number
---@param b number
---@return number
function M.add(a, b) return a + b end
```
]===],
    },
    {
        code = "L6010", name = "incomplete-signature-doc", group = "pedantic",
        summary = "an annotated function with some parameters or returns undocumented",
        explain = [===[
Once a function has annotations, they cover every parameter and return.

```lua
---@param a number
local function add(a, b) return a + b end
```

```lua
---@param a number
---@param b number
---@return number
local function add(a, b) return a + b end
```
]===],
    },
    -- luna's own lints (src/luals/diagnostics/).
    {
        code = "L3050", name = "std-alias", group = "style",
        summary = "`require(\"std.x\")` instead of `require(\"@std.x\")`",
        explain = [===[
`std.x` is an alias the runtime accepts; `@std.x` is the module's name.
One spelling makes modules easy to find (`luna lint --fix` rewrites it).

```lua
local fs = require("std.fs")
```

```lua
local fs = require("@std.fs")
```
]===],
    },
    {
        code = "L3051", name = "redundant-nil", group = "style",
        summary = "`local x = nil`",
        explain = [===[
A local without a value starts as nil.

```lua
local result = nil
```

```lua
local result
```
]===],
    },
    {
        code = "L4050", name = "flippable-negation", group = "complexity",
        summary = "`not (a == b)` instead of `a ~= b`",
        explain = [===[
The negation of a comparison reads better as the opposite comparison.

```lua
if not (kind == "file") then end
```

```lua
if kind ~= "file" then end
```
]===],
    },
    {
        code = "L4051", name = "bool-comparison", group = "complexity",
        summary = "a boolean compared with `true` or `false`",
        explain = [===[
`ok == true` is `ok`, and `ok == false` is `not ok`, when `ok` is a
boolean (only then: for a value that may be nil, `== false` and `not`
differ, and it is not reported).

```lua
local ok = fs.exists(path)
if ok == false then end
```

```lua
if not ok then end
```
]===],
    },
    {
        code = "L5050", name = "concat-in-loop", group = "perf",
        summary = "a string grown with `..` in a loop",
        explain = [===[
Lua strings are immutable: `s = s .. x` copies all of `s` at each step,
which is quadratic in the length. Collect the parts in a table and join
them once.

```lua
local out = ""
for _, line in ipairs(lines) do out = out .. line .. "\n" end
```

```lua
local parts = {}
for _, line in ipairs(lines) do parts[#parts + 1] = line end
local out = table.concat(parts, "\n") .. "\n"
```
]===],
    },
    {
        code = "L5051", name = "table-insert-append", group = "perf",
        summary = "`table.insert(t, v)` to append",
        explain = [===[
`t[#t + 1] = v` appends without a function call. `luna lint --fix`
leaves it to you: `table.insert` sets without `__newindex` and reads the
length after the value is computed, so the two differ for a table with a
metatable or a value whose call appends too.

```lua
table.insert(items, item)
```

```lua
items[#items + 1] = item
```
]===],
    },
}
