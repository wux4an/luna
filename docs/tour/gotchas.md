---
title: Lua 5.1 traps
order: 110
---

# Lua 5.1 traps

By the end of this page you know the differences from other languages, and from later versions of Lua, that cost people the most time. Each trap has the surprise, an example, and the fix. Most of them come from Lua 5.1 itself, not from luna.

## Lists start at 1

The first item of a list is at index 1. Index 0 is an ordinary key that holds nothing:

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

Loop with `for i = 1, #t`, and append with `t[#t + 1] = value`.

## The length of a table with holes

`#` counts a list. After you set the last item to `nil`, the length shrinks:

```lua
local t = {1, 2, 3}
t[3] = nil
#t --> 2
```

Lua does not define the length of a table with a `nil` in the middle. The result can be any border: a position that holds a value and is followed by `nil`. Keep lists free of holes, or keep the count in a field of your own. `ipairs` also stops at the first `nil`:

```lua
local seen = 0
for _ in ipairs({1, 2, nil, 4}) do seen = seen + 1 end
seen --> 2
```

## Zero and the empty string are true

Only `nil` and `false` are false. In C, Python or JavaScript, `0` and `""` are false. In Lua they are true:

```lua
local count = 0
if count then count = "still true" end
count --> "still true"
```

Write the comparison you mean: `if count == 0 then`.

## Not equal is ~=

The operator is `~=`. The text `!=` is a syntax error:

```lua
assert(loadstring("return 1 != 2")) --> error: near '!'
1 ~= 2 --> true
```

## A dot is not a colon

`s:upper()` passes `s` as the first argument. `s.upper()` passes nothing. Use `:` to call a method and `.` to read a field:

```lua
local s = "lua"
s:upper() --> "LUA"
s.upper(s) --> "LUA"
s.upper() --> error: bad argument #1 to 'upper'
```

## A typo makes a global

Assigning to a name that you did not declare creates a global. Reading one gives `nil`. A typo is not an error, it is a silent bug:

```lua
local total = 10
tota1 = total + 1
total --> 10
tota1 --> 11
```

Write `local` for every variable. To catch the mistakes that remain, give `_G` a metatable that raises an error on a missing name. The block below removes it at the end:

```lua
local ok, err = pcall(function()
  setmetatable(_G, {
    __index = function(_, name) error("undefined variable: " .. name, 2) end,
  })
  return missing_name
end)
setmetatable(_G, nil)
ok --> false
err:match("undefined variable: missing_name") --> "undefined variable: missing_name"
```

## Every number is a double

All numbers are 64-bit floating-point values. Integers above 2^53 lose their last digits, and `tostring` shows 14 digits:

```lua
2^53 + 1 == 2^53 --> true
tostring(2^53) --> "9.007199254741e+15"
tostring(1e14) --> "1e+14"
string.format("%.0f", 2^53) --> "9007199254740992"
```

Use `string.format("%d", n)` or `%.0f` to print a whole number in full. When you need exact integers, use [`@std.int64`](../std/text.md).

## Floating-point numbers are not exact

Decimal fractions such as 0.1 have no exact binary form. Two sums that look equal can differ in the last bit. Compare with a tolerance:

```lua
0.1 + 0.7 == 0.8 --> false
math.abs((0.1 + 0.7) - 0.8) < 1e-9 --> true
```

## Integer division and bit operators do not exist

Lua 5.1 has no `//` and no `&`, `|`, `~`, `<<` or `>>`. For integer division, use `math.floor(a / b)`. For bits, use the functions of [`@std.bit`](../std/text.md). This program uses `&`:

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
math.floor(7 / 2) --> 3
math.floor(-7 / 2) --> -4
```

## goto and continue

Lua 5.1 has no `goto` statement and no `continue`. `goto` is an ordinary name, so `local goto = 1` is legal. Use an `if` around the rest of the loop body, as [Control flow](control.md) shows.

## Comparing numbers and strings

`==` between a number and a string is always `false`. The order operators `<` and `<=` raise an error for that pair. Two strings compare as text, so `"10"` comes before `"9"`:

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
"10" < "9" --> true
```

Convert one side first with `tonumber` or `tostring`.

## Strings are not tables of characters

You cannot index a string with a number or assign to it. Use `sub` to read one character:

```lua
local s = "lua"
s[1] --> nil
s:sub(1, 1) --> "l"
```

## Patterns are not regular expressions

The patterns of `find`, `match` and `gsub` have no alternation, so `|` is an ordinary character. See [Strings and patterns](strings.md). For regular expressions, use [`@std.regex`](../std/text.md), which is PCRE2:

```lua
("dog"):find("cat|dog") --> nil
```

## string.rep takes no separator

The second argument of `string.rep` is the count. A third argument is silently ignored. Build the joined text with `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({"ab", "ab", "ab"}, "-") --> "ab-ab-ab"
```

## The format directives

`%d` formats an integer. A fraction is cut off without an error. `%s` raises an error for `nil` and for tables:

```lua
string.format("%d", 3.5) --> "3"
string.format("%s", nil) --> error: string expected, got nil
string.format("%s", tostring(nil)) --> "nil"
```

Use `%.2f` or `%g` for a fraction, and `tostring` for any value.

## Names from later versions of Lua are missing

Some functions of later Lua versions do not exist in Lua 5.1, and some have other names. Reading a missing name gives `nil`, and calling it raises an error:

| Later Lua | In Lua 5.1 | Use instead |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | none | `{n = select("#", ...), ...}` |
| `utf8` library | none | [`@std.utf8`](../std/text.md) |
| `math.type`, `math.tointeger` | none | [`@std.int64`](../std/text.md) |
| `rawlen` | none | `#` |
| `_ENV` | `setfenv`, `getfenv` | [Modules](modules.md) |
| `load(text)` | `loadstring(text)` | `loadstring` |
| `coroutine.close`, `coroutine.isyieldable` | none | none |
| escapes `\x41`, `\z`, `\u{41}` | `\65` | `string.char` |

```lua
table.unpack --> nil
utf8 --> nil
math.type --> nil
_ENV --> nil
type(unpack) --> "function"
```

## Some metamethods do not work

Lua 5.1 ignores `__len` on a table, and has no `__pairs`. `__gc` works only for userdata. See [Metatables and objects](objects.md):

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

## A call in the middle gives one value

A function that returns several values gives all of them only at the end of a list. Anywhere else you get the first one:

```lua
local function pair() return "a", "b" end
#{pair(), pair()} --> 3
#{pair(), "x"} --> 2
```

Next: [Projects](../projects/index.md), where you build real programs.
