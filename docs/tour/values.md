---
title: Values and types
order: 10
---

# Values and types

By the end of this page you know the types of Lua 5.1, what counts as true, how numbers behave, and how strings work.

## The eight types

`type` returns the name of a value's type. A variable has no type: its value has one.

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

A `thread` is a coroutine, and `userdata` is a value made by C code, such as an open file.

## Nil and booleans

`nil` is the value of something that is not there: an unset variable, a missing field or a missing argument. Only `nil` and `false` count as false. Every other value is true, including `0` and the empty string:

```lua
local config = {port = 8080}
config.host --> nil
(0 and "zero is true") --> "zero is true"
(("") and "empty is true") --> "empty is true"
```

## Numbers

Lua 5.1 has one number type: a 64-bit floating-point number. There are no integers. Whole numbers are exact up to 2^53. Write numbers in decimal, with an exponent, or in hexadecimal:

```lua
3 == 3.0 --> true
2^53 + 1 == 2^53 --> true
1e3 --> 1000
0xff --> 255
```

Dividing by zero does not raise an error. It gives infinity, or `NaN` ("not a number") for `0/0`. `NaN` is the only value that is not equal to itself:

```lua
1 / 0 --> math.huge
0 / 0 ~= 0 / 0 --> true
```

## Strings

A string is an immutable sequence of bytes. No operation changes a string: each one returns a different string. `#` counts bytes, not characters:

```lua
#"Lua" --> 3
#"héllo" --> 6
```

The letter `é` takes two bytes in UTF-8. Use [`@std.utf8`](../std/text.md) to count characters.

Write a string with single or double quotes. Escapes start with a backslash. `\65` is a decimal byte value; Lua 5.1 has no `\x41` and no `\u{...}`:

```lua
"tab:\tend" --> "tab:\tend"
'it\'s' --> "it's"
"\65\66\67" --> "ABC"
```

A string in long brackets has no escapes and can span lines. Lua drops a newline right after the opening bracket. Add `=` signs when the text contains `]]`:

```lua
[[C:\temp]] --> "C:\\temp"
[==[a]]b]==] --> "a]]b"
local poem = [[
first
second]]
poem --> "first\nsecond"
```

## Joining and converting

`..` joins strings. Lua converts a string to a number in arithmetic, and a number to a string in `..`. Comparisons never convert:

```lua
"Lua " .. 5.1 --> "Lua 5.1"
"10" + 5 --> 15
10 .. 20 --> "1020"
"10" == 10 --> false
```

`tostring` and `tonumber` convert on purpose. `tonumber` returns `nil` when the text is not a number. A second argument is the base, from 2 to 36:

```lua
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
tonumber("ff", 16) --> 255
tostring(12.5) --> "12.5"
```

## How numbers print

`tostring` uses 14 significant digits and writes whole numbers without a decimal point:

```lua
tostring(10 / 2) --> "5"
tostring(0.1 + 0.2) --> "0.3"
tostring(1e15) --> "1e+15"
```

Next: [Variables, scope and operators](variables.md).
