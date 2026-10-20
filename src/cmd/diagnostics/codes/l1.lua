-- L1xxx: correctness lints (deny by default: they fail `luna lint` and
-- `luna build`). Names are LuaLS's (its diagnostics), so
-- `---@diagnostic disable-next-line: <name>` works in the editor too.
return {
    {
        code = "L1000", name = "parse-error", group = "correctness",
        summary = "LuaLS's parser cannot read the code",
        explain = [===[
The file does not parse (a missing `end`, a stray symbol, `=` where `==`
was meant): Lua refuses to load it (E01xx), and LuaLS checks nothing
after the error. The message names what it expected.

```lua
if ready then
    start()
```

```lua
if ready then
    start()
end
```
]===],
    },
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
    -- luna's own lints (src/luals/diagnostics/).
    {
        code = "L1050", name = "missing-std-module", group = "correctness",
        summary = "a require of a module @std does not have",
        explain = [===[
`require("@std.x")` (or `std.x`) names no module of @std: the program
fails as it loads it (E0302). Usually a misspelling.

```lua
local json = require("@std.jsno")
```

```lua
local json = require("@std.json")
```
]===],
    },
    {
        code = "L1051", name = "thread-upvalue", group = "correctness",
        summary = "a thread's function uses a local of the code around it",
        explain = [===[
`async.thread(fn)` and `pool:run(fn)` send `fn` as bytecode to a Lua
state of its own: the locals it captures (its upvalues) do not exist
there, and the call raises. Require modules inside the function and pass
values as arguments.

```lua
local json = require("@std.json")
async.thread(function(text) return json.decode(text) end, text)
```

```lua
async.thread(function(text)
    return require("@std.json").decode(text)
end, text)
```
]===],
    },
    {
        code = "L1052", name = "embed-unresolved", group = "correctness",
        summary = "an `embed.files`/`embed.file` call `luna build` cannot resolve",
        explain = [===[
`luna build` finds what to embed on the bytecode: literal strings, on a
local (or upvalue) holding a literal `require("@std.embed")`, or a call
chained on it. Anything else (a variable pattern, `embed` from a global
or another module) is not followed, and the binary fails at that call.

```lua
local embed = require("@std.embed")
local dir = "assets/*"
local assets = embed.files(dir)
```

```lua
local assets = embed.files("assets/*")
```
]===],
    },
    {
        code = "L1053", name = "format-arguments", group = "correctness",
        summary = "a literal format that gets fewer values than it takes, or a conversion Lua has not",
        explain = [===[
`string.format` takes one value per conversion (`%%` takes none). Too
few raise "bad argument"; a conversion Lua 5.1 has not (`%y`, `%b`)
raises "invalid option" (E0215). Too many values are dropped without an
error: that is L2054 (format-extra-arguments), a warning.

```lua
print(("%s has %d items"):format(name))
```

```lua
print(("%s has %d items"):format(name, #items))
```
]===],
    },
    {
        code = "L1054", name = "int64-number-compare", group = "correctness",
        summary = "an int64 compared with a plain number",
        explain = [===[
Lua 5.1 never compares a userdata with a number: `x < 10` raises for an
int64 (E0221), and `x == 10` is always false. Compare with a method, or
make the number an int64.

```lua
local int64 = require("@std.int64")
local size = int64("5000000000")
if size > 0 then end
```

```lua
if not size:le(0) then end
if size > int64(0) then end
if size:cmp(5) == 0 then end
```
]===],
    },
}
