---
title: Variables, scope and operators
order: 20
---

# Variables, scope and operators

By the end of this page you know where a variable lives, how assignment works, and what every operator does.

## Local and global variables

A variable is global unless you declare it with `local`. A global lives in the table `_G`. A local lives only in its block and is faster. Declare every variable with `local`:

```lua
counter = 1
_G.counter --> 1
local limit = 10
_G.limit --> nil
```

## Blocks and shadowing

A local is visible from the line after its declaration to the end of its block. A block is a function body, the body of a statement, or the code between `do` and `end`. A local with the name of an outer variable shadows it:

```lua
local port = 8080
do
  local port = 9090
  assert(port == 9090)
end
port --> 8080
```

In `local name = name .. "!"`, the right side still refers to the outer `name`.

## Multiple assignment

Lua evaluates every expression on the right before it assigns, so a swap needs no temporary. Missing values are `nil`, and extra values are dropped:

```lua
local a, b = 1, 2
a, b = b, a
a --> 2
b --> 1
local first, second, third = 1, 2
third --> nil
```

The order of the assignments themselves is not defined. Do not write `i, t[i] = i + 1, 20`.

## Arithmetic

The operators are `+`, `-`, `*`, `/`, `%`, `^` and unary `-`. All work on doubles, and `/` never rounds. The remainder `a % b` is `a - math.floor(a / b) * b`, so it has the sign of `b`:

```lua
7 / 2 --> 3.5
2 ^ 10 --> 1024
7 % 3 --> 1
-7 % 3 --> 2
7 % -3 --> -2
```

## Comparison

`==` and `~=` never convert types: values of different types are different. Tables, functions and coroutines are equal only when they are the same value in memory. The order operators work on two numbers or two strings, and raise an error for any other pair:

```lua
1 == 1.0 --> true
{} == {} --> false
"10" < "9" --> true
1 < "2" --> error: attempt to compare number with string
{} < {} --> error: attempt to compare two table values
```

## Logic: and, or, not

`and` and `or` stop as soon as the result is known, and return one of their operands. `a and b` returns `a` if `a` is false, otherwise `b`. `a or b` returns `a` if `a` is true, otherwise `b`. `not` always returns a boolean:

```lua
nil and 1 --> nil
false or "default" --> "default"
not 0 --> false
```

The idiom `x = x or default` sets a default when `x` is `nil` or `false`. The ternary `cond and a or b` works only when `a` is true; if `a` is `nil` or `false`, you get `b`:

```lua
local options
(options or {}).port --> nil
(true and "loud" or "quiet") --> "loud"
(true and false or "quiet") --> "quiet"
```

## Length and concatenation

`#` is the length of a string in bytes or of a list. `..` converts numbers; write a space after a number, because `5..` is a malformed number:

```lua
#{10, 20, 30} --> 3
"v" .. 5 .. "." .. 1 --> "v5.1"
```

## Precedence

From the lowest to the highest:

| Operators | Associativity |
|---|---|
| `or` | left |
| `and` | left |
| `<` `>` `<=` `>=` `~=` `==` | left |
| `..` | right |
| `+` `-` | left |
| `*` `/` `%` | left |
| `not` `#` `-` (unary) | left |
| `^` | right |

```lua
-2 ^ 2 --> -4
2 ^ 3 ^ 2 --> 512
not 1 == 2 --> false
```

The last line is `(not 1) == 2`. Use parentheses when in doubt.

Next: [Tables](tables.md).
