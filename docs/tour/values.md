---
title: Values and types
order: 10
---

# Values and types

By the end of this page you know every type of value in Lua 5.1, what counts as true, how numbers behave, and how strings work. Each section stands alone.

## The eight types

Lua has eight types. The function `type` returns the name of a value's type as a string:

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
type(coroutine.create(function() end)) --> "thread"
type(io.stdout) --> "userdata"
```

`thread` is a coroutine, and `userdata` is a value made by C code, such as an open file. You write the other six types in Lua code. A variable has no type: its value has one, and the variable can hold any value.

```lua
local x = 10
x = "ten"
type(x) --> "string"
```

## Nil and booleans

`nil` is the value of something that is not there: a variable you did not set, a field that does not exist, or a missing argument. It is the only value of its type.

```lua
local config = {port = 8080}
config.host --> nil
undeclared_name --> nil
```

Only `nil` and `false` count as false in a condition. Every other value is true, including `0` and the empty string:

```lua
local function truthy(v)
  if v then return true end
  return false
end

truthy(nil) --> false
truthy(false) --> false
truthy(0) --> true
truthy("") --> true
truthy({}) --> true
```

## Numbers

Lua 5.1 has one number type: a 64-bit floating-point number (a double). There are no integers. Whole numbers are exact up to 2^53, which is 9007199254740992:

```lua
type(3) --> "number"
type(3.0) --> "number"
3 == 3.0 --> true
2^53 + 1 == 2^53 --> true
```

Write numbers in decimal, with an exponent, or in hexadecimal:

```lua
1e3 --> 1000
2.5e-2 --> 0.025
0xff --> 255
.5 --> 0.5
```

Division always gives a float result. Dividing by zero does not raise an error. It gives infinity, or `NaN` ("not a number") for `0/0`:

```lua
1 / 0 --> math.huge
-1 / 0 --> -math.huge
0 / 0 ~= 0 / 0 --> true
```

`NaN` is the only value that is not equal to itself. Use `v ~= v` to test for it.

## Strings

A string is an immutable sequence of bytes. No operation changes a string: each one returns a different string. Lua does not know about characters or encodings, so `#` counts bytes:

```lua
#"Lua" --> 3
#"héllo" --> 6
```

The letter `é` takes two bytes in UTF-8. Use [`@std.utf8`](../std/text.md) to count characters.

Write a string with single or double quotes. Escapes start with a backslash:

```lua
"tab:\tend" --> "tab:\tend"
"quote: \"" --> 'quote: "'
'it\'s' --> "it's"
"\65\66\67" --> "ABC"
"line1\nline2" --> "line1\nline2"
```

`\65` is a decimal byte value. Lua 5.1 has no `\x41` and no `\u{...}` escape. A backslash followed by a newline puts a newline in the string.

## Long strings

A string in long brackets `[[ ... ]]` has no escapes and can span lines. Lua drops a newline that comes right after the opening bracket. Add `=` signs, as in `[==[ ... ]==]`, when the text contains `]]`:

```lua
[[C:\temp]] --> "C:\\temp"
local poem = [[
first
second]]
poem --> "first\nsecond"
[==[a]]b]==] --> "a]]b"
```

## Joining strings

The operator `..` joins two strings. It builds a fresh string each time, so a long loop that appends is slow. [Strings and patterns](strings.md) shows the fast way.

```lua
"Lua " .. "5.1" --> "Lua 5.1"
```

## Converting between numbers and strings

Lua converts a string to a number when you use it in arithmetic, and a number to a string when you use it with `..`. Comparisons never convert:

```lua
"10" + 5 --> 15
"3" * "4" --> 12
10 .. 20 --> "1020"
"10" == 10 --> false
```

Convert on purpose with `tostring` and `tonumber`. `tonumber` returns `nil` when the text is not a number. A second argument is the base, from 2 to 36:

```lua
tostring(12.5) --> "12.5"
tonumber("0x1F") --> 31
tonumber("  42  ") --> 42
tonumber("12abc") --> nil
tonumber("ff", 16) --> 255
tonumber("1010", 2) --> 10
```

## How numbers print

`tostring` formats a number with 14 significant digits, and writes whole numbers without a decimal point:

```lua
tostring(10 / 2) --> "5"
tostring(0.1 + 0.2) --> "0.3"
tostring(1 / 3) --> "0.33333333333333"
tostring(1e15) --> "1e+15"
tostring(2^53) --> "9.007199254741e+15"
```

The value `0.1 + 0.2` is not exactly `0.3`, only close to it. The [Lua 5.1 traps](gotchas.md) page shows how to compare floats.

Next: [Variables, scope and operators](variables.md).
