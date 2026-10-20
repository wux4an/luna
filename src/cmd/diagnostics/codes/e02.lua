-- E02xx: errors while a program runs, from Lua 5.1's VM and libraries
-- (ldebug.c, ldo.c, lauxlib.c, lstrlib.c, liolib.c) and luna's runtime.
return {
    {
        code = "E0201", name = "call-nil",
        summary = "a call of a variable that holds nil",
        explain = [===[
The program called a global, local or upvalue whose value is `nil`: a
misspelled name, a function defined later than it is called, or a module
that returned nothing.

```lua
prnit("hello")
```

Call the name that exists, or define the function before the call:

```lua
print("hello")
```
]===],
    },
    {
        code = "E0202", name = "call-non-function",
        summary = "a call of a value that is not a function",
        explain = [===[
A number, a string, a table without `__call` or a boolean was called as a
function, often a variable that shadows a function of the same name.

```lua
local print = 1
print("hello")
```

Rename the variable, or call the function it was meant to be:

```lua
local count = 1
print("hello", count)
```
]===],
    },
    {
        code = "E0203", name = "index-nil",
        summary = "a field read or written on nil",
        explain = [===[
`a.b` or `a[b]` was used while `a` was `nil`: a missing field one level
up, a function that returned nothing, a misspelled name.

```lua
local config = {}
print(config.server.port)
```

Check the value before going deeper, or give it a default:

```lua
local server = config.server or {}
print(server.port)
```
]===],
    },
    {
        code = "E0204", name = "call-nil-field",
        summary = "a call of a field or method that does not exist",
        explain = [===[
`t.f()` or `t:f()` was called but `t` has no `f`: a misspelled function
name (`fs.raed`), a method of another type, a module that does not export
it. `luna lint` finds most of these before the program runs.

```lua
local fs = require("@std.fs")
local text = fs.raed("notes.txt")
```

Use the name the module exports:

```lua
local text = fs.read("notes.txt")
```
]===],
    },
    {
        code = "E0205", name = "arithmetic-on-nil",
        summary = "arithmetic with a value that is nil",
        explain = [===[
`+`, `-`, `*`, `/`, `%`, `^` or unary `-` got `nil`: a missing field, a
variable never set, a function that returned nothing.

```lua
local totals = {}
totals.apples = totals.apples + 1
```

Start from a value:

```lua
totals.apples = (totals.apples or 0) + 1
```
]===],
    },
    {
        code = "E0206", name = "arithmetic-on-non-number",
        summary = "arithmetic with a table, a boolean or a string that is no number",
        explain = [===[
Arithmetic works on numbers, and on strings that read as numbers
(`"10" + 1` is 11). A table without the metamethod, a boolean or a string
like `"ten"` cannot take part.

```lua
local n = "ten" + 1
```

Convert first, and handle what is not a number:

```lua
local n = (tonumber(input) or 0) + 1
```
]===],
    },
    {
        code = "E0207", name = "concat-non-string",
        summary = "`..` with nil, a table or a boolean",
        explain = [===[
`..` joins strings and numbers. `nil`, a boolean or a table (without
`__concat`) cannot be joined.

```lua
local name
print("hello " .. name)
```

Convert with `tostring`, or give a default:

```lua
print("hello " .. tostring(name or "world"))
```
]===],
    },
    {
        code = "E0208", name = "compare-types",
        summary = "`<`, `<=`, `>` or `>=` between values of different types",
        explain = [===[
Order comparisons need two numbers or two strings (or tables with
`__lt`/`__le`). A number compared with a string, or anything with `nil`,
is an error.

```lua
if input > 10 then end -- input is "12", a string
```

Convert one side:

```lua
if tonumber(input) > 10 then end
```
]===],
    },
    {
        code = "E0209", name = "table-index-nil",
        summary = "a table key that is nil or NaN",
        explain = [===[
A table cannot have `nil` or NaN as a key: `t[nil] = v` raises (reading
`t[nil]` gives nil).

```lua
local counts = {}
counts[word] = 1 -- word is nil
```

Skip the missing key:

```lua
if word ~= nil then counts[word] = 1 end
```
]===],
    },
    {
        code = "E0210", name = "bad-argument",
        summary = "a function got an argument of the wrong type or value",
        explain = [===[
A library function checked its argument and refused it: the message
names the argument's position, the function, what it expected and what it
got.

```lua
table.insert(nil, 1)
-- bad argument #1 to 'insert' (table expected, got nil)
```

Pass what the function expects:

```lua
local list = {}
table.insert(list, 1)
```
]===],
    },
    {
        code = "E0211", name = "stack-overflow",
        summary = "too many calls inside one another",
        explain = [===[
A function called itself (or a cycle of functions called each other)
without end, or recursion went deeper than Lua's stack allows.

```lua
local function count(n) return count(n + 1) end
count(1)
```

Give the recursion an end, or use a loop:

```lua
local function count(n) if n > 10 then return n end return count(n + 1) end
```
]===],
    },
    {
        code = "E0212", name = "yield-across-c",
        summary = "a coroutine yielded through a C function or a metamethod",
        explain = [===[
Lua 5.1 cannot suspend a coroutine while a C function or a metamethod is
on its stack (a `table.sort` comparator, an `__index` function, a
`gsub` callback). luna lets waits pass through `pcall`, but not those.

```lua
table.sort(list, function(a, b) coroutine.yield() return a < b end)
```

Do the waiting before or after, outside the callback:

```lua
local keys = fetch_all()
table.sort(keys)
```
]===],
    },
    {
        code = "E0213", name = "assertion-failed",
        summary = "`assert` got a false value without a message",
        explain = [===[
`assert(v)` raises when `v` is `nil` or `false`. With functions that
return `nil, message`, `assert(f())` raises that message; without one the
text is "assertion failed!".

```lua
assert(#items > 0)
```

Give `assert` a message that says what was expected:

```lua
assert(#items > 0, "at least one item expected")
```
]===],
    },
    {
        code = "E0214", name = "bad-pattern",
        summary = "a malformed Lua pattern",
        explain = [===[
A pattern given to `string.find`, `match`, `gmatch` or `gsub` is not
valid: a `%` at the end, a `[` set that never closes, an unbalanced
capture, `%b` or `%f` without their arguments.

```lua
("a.b"):find("[.")
```

Close the set, or search plainly:

```lua
("a.b"):find(".", 1, true)
```
]===],
    },
    {
        code = "E0215", name = "bad-format",
        summary = "a `string.format` directive Lua does not know",
        explain = [===[
`string.format` takes `%d %i %u %c %x %X %o %e %E %f %g %G %q %s %%` with
flags, width and precision; another letter, or a width over 99, is an
error.

```lua
string.format("%y", 1)
```

Use a directive Lua has:

```lua
string.format("%d", 1)
```
]===],
    },
    {
        code = "E0216", name = "closed-file",
        summary = "a file used after it was closed",
        explain = [===[
A file handle was read, written or closed again after `close`.

```lua
local f = io.open("a.txt")
f:close()
print(f:read("*a"))
```

Read before closing (with `@std.fs`, `fs.read` does both):

```lua
local text = require("@std.fs").read("a.txt")
```
]===],
    },
    {
        code = "E0217", name = "out-of-memory",
        summary = "the program ran out of memory",
        explain = [===[
An allocation failed: a string or a table grew without end, often by
appending in a loop that never stops.

```lua
local s = ""
while true do s = s .. "x" end
```

Bound the loop, and build big strings in a table:

```lua
local parts = {}
for i = 1, 1000 do parts[i] = "x" end
local s = table.concat(parts)
```
]===],
    },
    {
        code = "E0218", name = "dead-coroutine",
        summary = "a coroutine resumed after it ended",
        explain = [===[
`coroutine.resume` was called on a coroutine that already returned or
failed.

```lua
local co = coroutine.create(function() end)
coroutine.resume(co)
assert(coroutine.resume(co))
```

Check its status first:

```lua
if coroutine.status(co) ~= "dead" then coroutine.resume(co) end
```
]===],
    },
    {
        code = "E0219", name = "for-not-number",
        summary = "a numeric `for` whose start, limit or step is no number",
        explain = [===[
`for i = a, b, c` needs numbers (or strings that read as numbers) for its
three values.

```lua
for i = 1, list do end -- list is a table
```

Use the length, or `ipairs`:

```lua
for i = 1, #list do end
```
]===],
    },
    {
        code = "E0220", name = "wait-in-for-iterator",
        summary = "an @std.async wait inside a generic `for`'s iterator, in a task",
        explain = [===[
Lua 5.1 calls a generic `for`'s iterator through a C call, so a task
cannot wait there: `for line in conn:lines()` inside `async.spawn` raises.
In the main code it works (luna pumps the loop).

```lua
async.spawn(function()
    for line in conn:lines() do print(line) end
end)
```

Call the reading function by hand:

```lua
async.spawn(function()
    while true do
        local line = conn:read_line()
        if not line then break end
        print(line)
    end
end)
```
]===],
    },
    {
        code = "E0221", name = "int64-compare",
        summary = "an @std.int64 compared with a number by `<`",
        explain = [===[
Lua 5.1 never compares a userdata with a number: `x < 10` raises when `x`
is an int64 (from @std.int64, SQLite rowids, JSON integers past 2^53).

```lua
local int64 = require("@std.int64")
local n = int64("9007199254740993")
if n < 10 then end
```

Use its methods, or make both sides int64:

```lua
if n:lt(10) then end
if n < int64(10) then end
```
]===],
    },
    {
        code = "E0222", name = "index-non-table",
        summary = "a field of a number, a boolean or a function",
        explain = [===[
`a.b` was used on a value that has no fields: a number, a boolean, a
function. (Strings have the methods of `string`.)

```lua
local count = 3
print(count.value)
```

Index the table you meant:

```lua
local stats = {count = 3}
print(stats.count)
```
]===],
    },
    {
        code = "E0299", name = "error-raised",
        summary = "an error the program raised itself (`error(...)`)",
        explain = [===[
The program called `error(message)` (or a library raised a message luna
has no code for). The message is the program's own: read it, and the
traceback says where it came from.

```lua
error("no configuration file")
```

Handle the case before raising, or return `nil, message` to the caller:

```lua
local function load()
    local text, err = fs.read("config.toml")
    if not text then return nil, err end
    return text
end
```
]===],
    },
}
