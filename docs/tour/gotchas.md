---
title: Lua 5.1 traps
order: 110
---

# Lua 5.1 traps

By the end of this page you know the differences from other languages, and from later versions of Lua, that cost people the most time. Each trap has the surprise, an example and the fix. Most come from Lua 5.1 itself, not from luna.

## Lists start at 1

Index 0 is an ordinary key that holds nothing. Loop with `for i = 1, #t` and append with `t[#t + 1] = value`. `#` is undefined for a list with holes: see [Tables](tables.md).

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## Zero and the empty string are true

Only `nil` and `false` are false. Write the comparison you mean: `if count == 0 then`.

```lua
local count = 0
if count then count = "still true" end
count --> "still true"
```

## Not equal is ~=

```lua
assert(loadstring("return 1 != 2")) --> error: near '!'
1 ~= 2 --> true
```

## A dot is not a colon

`s:upper()` passes `s` as the first argument; `s.upper()` passes nothing.

```lua
local s = "lua"
s:upper() --> "LUA"
s.upper() --> error: bad argument #1 to 'upper'
```

## A typo makes a global

Assigning to an undeclared name creates a global, and reading one gives `nil`. Write `local` for every variable. To catch the rest, give `_G` a metatable that raises on a missing name (this block removes it at the end):

```lua
local total = 10
tota1 = total + 1
total --> 10

local ok, err = pcall(function()
  setmetatable(_G, {__index = function(_, name) error("undefined variable: " .. name, 2) end})
  return missing_name
end)
setmetatable(_G, nil)
err:match("undefined variable: missing_name") --> "undefined variable: missing_name"
```

## Every number is a double

Integers above 2^53 lose digits, `tostring` shows 14, and decimal fractions are not exact. Print a whole number in full with `%.0f`, compare floats with a tolerance, and use [`@std.int64`](../std/text.md) for exact integers:

```lua
2^53 + 1 == 2^53 --> true
tostring(1e14) --> "1e+14"
string.format("%.0f", 2^53) --> "9007199254740992"
0.1 + 0.7 == 0.8 --> false
math.abs((0.1 + 0.7) - 0.8) < 1e-9 --> true
```

## Integer division and bit operators do not exist

There is no `//` and no `&`, `|`, `~`, `<<` or `>>`, and no `goto` or `continue` ([Control flow](control.md) has the replacements). Use `math.floor(a / b)` for integer division and [`@std.bit`](../std/text.md) for bits. This program uses `&`:

```sh
echo 'print(5 & 3)' > bits.lua
luna run bits.lua
```

```text
error[E0102]: ')' expected near '&'
  --> bits.lua:1:9
   |
 1 | print(5 & 3)
   |         ^
   |
   = note: `luna --explain E0102`
```

```lua
math.floor(-7 / 2) --> -4
```

## Comparing numbers and strings

`==` between a number and a string is always `false`, and `<` raises an error. Two strings compare as text. Convert with `tonumber` or `tostring`.

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
"10" < "9" --> true
```

## string.rep takes no separator

A third argument is silently ignored. Use `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({"ab", "ab", "ab"}, "-") --> "ab-ab-ab"
```

## Names from later versions are missing

Reading a missing name gives `nil`, and calling it raises an error.

| Later Lua | In Lua 5.1 | Use instead |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | none | `{n = select("#", ...), ...}` |
| `utf8` module | none | [`@std.utf8`](../std/text.md) |
| `math.type`, `math.tointeger` | none | [`@std.int64`](../std/text.md) |
| `rawlen` | none | `#` |
| `_ENV` | `setfenv`, `getfenv` | [Modules](modules.md) |
| `load(text)` | `loadstring(text)` | `loadstring` |
| `\x41`, `\z`, `\u{41}` | `\65` | `string.char` |

```lua
table.unpack --> nil
utf8 --> nil
_ENV --> nil
type(unpack) --> "function"
```

## Some metamethods do not work

`__len` is ignored on tables, and there is no `__pairs`. See [Metatables and objects](objects.md).

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

Next: [Projects](../projects/index.md), where you build real programs.
