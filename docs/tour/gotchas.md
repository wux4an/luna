---
title: Lua 5.1 traps
order: 90
---

# Lua 5.1 traps

These are the differences from other languages, and from later versions of Lua, that cost people the most time. Each one has an example. Most of them come from Lua 5.1 itself, not from luna.

## Lists start at 1

The first element of a list is at index 1. Index 0 is an ordinary key that holds nothing:

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## The length of a table with holes

`#` counts a list. After you set the last element to `nil`, the length shrinks:

```lua
local t = {1, 2, 3}
t[3] = nil
#t --> 2
```

Lua does not define the length of a table with a `nil` in the middle. The result can be any border of the table: a position that holds a value and is followed by `nil`. Keep lists free of holes, or keep the count in a field of your own.

## Every number is a double

All numbers are 64-bit floating-point values. Integers above 2^53 lose their last digits, and `print` shows 14 digits:

```lua
2^53 + 1 == 2^53 --> true
tostring(2^53) --> "9.007199254741e+15"
```

When you need exact integers, use [`@std.int64`].

## Bit operators and integer division do not exist

Lua 5.1 has no `&`, `|`, `~`, `<<` or `>>` operators, and no `//`. Use the functions of [`@std.bit`] for bits, and `math.floor(a / b)` for integer division. This program uses `&`:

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

## goto and continue

Lua 5.1 has no `goto` statement and no `continue`. `goto` is an ordinary name, so `local goto = 1` is legal. Use an `if` around the rest of the loop body, as [Control flow and loops](control.md) shows.

## Comparisons between numbers and strings

`==` between a number and a string is always `false`. The order operators `<` and `<=` raise an error for that pair:

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
```

Convert one side first with `tonumber` or `tostring`.

## Patterns are not regular expressions

The patterns of `string.find`, `match` and `gsub` have classes such as `%d` and `%a`. They have no alternation, so `|` is an ordinary character:

```lua
string.find("dog", "cat|dog") --> nil
("a1b22"):match("%d+") --> "1"
```

For regular expressions, use [`@std.regex`], which is PCRE2.

## string.rep takes no separator

The second argument of `string.rep` is the count. A separator is silently ignored. Build the joined text with `table.concat` instead:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({ "ab", "ab", "ab" }, "-") --> "ab-ab-ab"
```

## Functions that do not exist

Some functions of later Lua versions are missing here, and some have other names:

| Later Lua | In Lua 5.1 | Use instead |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | none | `{...}` with `select("#", ...)` |
| `utf8` library | none | [`@std.utf8`] |
| `coroutine.close` | none | none: a coroutine ends when its function returns |

## The length metamethod works only for userdata

Lua 5.1 ignores `__len` on a table. The `#` operator still counts the table's list part:

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

## The %d directive cuts off the fraction

`%d` formats an integer. A fraction is cut off without an error:

```lua
string.format("%d", 3.5) --> "3"
```

Use `%.2f` or `%g` when you want the fraction.

Next: [Projects](../projects/index.md), where you build real programs.
