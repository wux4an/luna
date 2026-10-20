-- L1xxx: correctness lints (deny by default: they fail `luna lint` and
-- `luna build`). Names are LuaLS's (its diagnostics), so
-- `---@diagnostic disable-next-line: <name>` works in the editor too.
return {
    {
        code = "L1001", name = "undefined-global", group = "correctness",
        summary = "a global nobody defines",
        explain = [===[
The name is read (or changed) as a global, but no file defines it and it
is none of Lua's: almost always a misspelling or a missing `local`.
Globals a host defines (`love`) go in `[lint] globals`.

```lua
pirnt("hello")
```

```lua
print("hello")
```
]===],
    },
    {
        code = "L1002", name = "undefined-field", group = "correctness",
        summary = "a field a value of a known type does not have",
        explain = [===[
The value's type is known (a module of `@std`, an annotated class) and it
has no such field: a misspelled function, a method of another type. It
fails at run time as E0204 or E0203.

```lua
local fs = require("@std.fs")
local text = fs.raed("notes.txt")
```

```lua
local text = fs.read("notes.txt")
```
]===],
    },
    {
        code = "L1003", name = "param-type-mismatch", group = "correctness",
        summary = "an argument of a type the parameter does not take",
        explain = [===[
The function's annotation (`---@param name type`) says what each
parameter takes; this argument cannot be that type.

```lua
local fs = require("@std.fs")
fs.read(42)
```

```lua
fs.read("notes.txt")
```
]===],
    },
    {
        code = "L1004", name = "assign-type-mismatch", group = "correctness",
        summary = "a value of the wrong type assigned to an annotated variable or field",
        explain = [===[
The variable or field is annotated (`---@type`, `---@field`) and gets a
value of another type.

```lua
---@type integer
local count = "three"
```

```lua
---@type integer
local count = 3
```
]===],
    },
    {
        code = "L1005", name = "return-type-mismatch", group = "correctness",
        summary = "a function returns a type its annotation does not allow",
        explain = [===[
`---@return type` promises what the function gives back; this `return`
breaks the promise, and every caller trusts it.

```lua
---@return integer
local function size() return "big" end
```

```lua
---@return integer
local function size() return 10 end
```
]===],
    },
    {
        code = "L1006", name = "missing-parameter", group = "correctness",
        summary = "a call with fewer arguments than the function needs",
        explain = [===[
The function's required parameters (not marked optional with `?`) are
not all given; the missing ones arrive as nil.

```lua
---@param a number
---@param b number
local function add(a, b) return a + b end
add(1)
```

```lua
add(1, 2)
```
]===],
    },
    {
        code = "L1007", name = "redundant-parameter", group = "correctness",
        summary = "a call with more arguments than the function takes",
        explain = [===[
The extra arguments are dropped: often a misplaced parenthesis or a
function that changed its parameters.

```lua
local function greet(name) print("hi " .. name) end
greet("ana", "!")
```

```lua
greet("ana")
```
]===],
    },
    {
        code = "L1008", name = "duplicate-index", group = "correctness",
        summary = "the same key twice in one table constructor",
        explain = [===[
The second value replaces the first: a copy-and-paste left behind, or a
key that should have been another.

```lua
local config = {port = 80, host = "a", port = 8080}
```

```lua
local config = {port = 8080, host = "a"}
```
]===],
    },
    {
        code = "L1009", name = "count-down-loop", group = "correctness",
        summary = "a numeric `for` from a high value to a low one without a negative step",
        explain = [===[
`for i = #t, 1 do` never runs: the default step is +1.

```lua
for i = #list, 1 do print(list[i]) end
```

```lua
for i = #list, 1, -1 do print(list[i]) end
```
]===],
    },
    {
        code = "L1010", name = "cast-type-mismatch", group = "correctness",
        summary = "a `---@cast` to a type the value cannot have",
        explain = [===[
`---@cast x T` tells the checker to treat `x` as `T`; `T` is not one of
the types `x` can hold.

```lua
---@type string
local s = "a"
---@cast s integer
```

```lua
---@type string|integer
local v = read()
---@cast v integer
```
]===],
    },
    {
        code = "L1011", name = "close-non-object", group = "correctness",
        summary = "a to-be-closed variable that is not an object",
        explain = [===[
A `<close>` variable needs a value with `__close`; this one has none
(Lua 5.4 syntax, which luna's 5.1 also refuses as E0113).

```lua
local x <close> = 1
```

```lua
local file = assert(io.open("a.txt"))
-- close it by hand in Lua 5.1
file:close()
```
]===],
    },
    {
        code = "L1012", name = "not-yieldable", group = "correctness",
        summary = "a call that waits, in a function that cannot wait",
        explain = [===[
A function annotated `---@async` (it waits) is called from one that is
not a coroutine context.

```lua
---@async
local function fetch() end
local function sync() fetch() end
```

```lua
---@async
local function caller() fetch() end
```
]===],
    },
    {
        code = "L1013", name = "global-in-nil-env", group = "correctness",
        summary = "a global used where `_ENV` is nil",
        explain = [===[
The code sets `_ENV` (or a `setfenv` environment) to nil, so no global
can be read or written there.

```lua
local _ENV = nil
print("x")
```

```lua
local print = print
local _ENV = nil
print("x")
```
]===],
    },
}
