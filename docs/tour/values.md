---
title: Values and strings
order: 10
---

# Values and strings

Lua has eight types of value. You use six of them most often:

| Type | Examples |
|---|---|
| `nil` | the value of a variable or field that has nothing in it |
| `boolean` | `true`, `false` |
| `number` | `42`, `3.5`, `1e6`, `0xff` |
| `string` | `"text"`, `'text'`, `[[text]]` |
| `table` | `{1, 2, 3}`, `{name = "Ada"}` |
| `function` | `print`, `function(x) return x end` |

The `type` function tells you which type a value has:

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
```

## Numbers

Lua 5.1 has one number type. Every number is a 64-bit floating-point value, so integers are exact only up to 2^53. The [Lua 5.1 traps](gotchas.md) page explains what that means, and [`@std.int64`] gives exact integers.

```lua
42 / 8 --> 5.25
7 % 3 --> 1
2 ^ 10 --> 1024
1 / 3 .. "" --> "0.33333333333333"
```

## Strings

A string is a sequence of bytes. Strings do not change: each operation returns a different string. Join strings with `..`:

```lua
"Lua " .. "5.1" --> "Lua 5.1"
"Lua " .. 5.1 --> "Lua 5.1"
("lua"):upper() --> "LUA"
("%s has %d items"):format("cart", 3) --> "cart has 3 items"
```

The `#` operator counts bytes, not characters. The letter `é` takes two bytes in UTF-8, so `#"héllo"` is 6. Use [`@std.utf8`] to count characters.

```lua
#"Lua" --> 3
#"héllo" --> 6
```

A long string in double square brackets has no escapes. A backslash stays a backslash:

```lua
[[C:\temp]] --> "C:\\temp"
```

To format numbers and text, use `string.format`, or the method `:format` on a string:

```lua
string.format("%5.2f", 3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
```

## Conversions

Lua converts a string to a number in arithmetic, and a number to a string in `..`. Other conversions are explicit:

```lua
"10" + 5 --> 15
10 .. "" --> "10"
tostring(12.0) --> "12"
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
```

`tonumber` returns `nil` when the text is not a number.

## True and false

Only `nil` and `false` are false. Zero and the empty string are true. The `or` operator returns its first true value, so it gives a default:

```lua
(0 and "zero is true") --> "zero is true"
(nil or "default") --> "default"
```

## Comparisons

`==` compares values of the same type. A string and a number are never equal, even when they look the same:

```lua
"10" == 10 --> false
"abc" < "abd" --> true
```

Next: [Tables](tables.md).
