---
title: Variables, scope and operators
order: 20
---

# Variables, scope and operators

By the end of this page you know where a variable lives, how assignment works, and what every operator does. You also have the precedence table.

## Local and global variables

A variable is global unless you declare it with `local`. A global lives in an ordinary table, `_G`. A local lives only in the block where you declare it, and it is faster. Declare every variable with `local`:

```lua
counter = 1
_G.counter --> 1

local limit = 10
_G.limit --> nil
```

Reading a global that was never set gives `nil`, not an error. A typo in a name becomes a silent `nil`. The [Lua 5.1 traps](gotchas.md) page shows how to catch it.

## Blocks and scope

A block is a function body, the body of `if`, `while`, `for` or `repeat`, or the code between `do` and `end`. A local is visible from the line after its declaration to the end of its block:

```lua
local x = 1
do
  local y = 2
  x = x + y
end
x --> 3
y --> nil
```

A local with the same name as an outer variable shadows it. The outer variable is untouched:

```lua
local port = 8080
do
  local port = 9090
  assert(port == 9090)
end
port --> 8080
```

In `local x = x`, the right side still refers to the outer `x`. The local starts to exist after the statement.

```lua
local name = "ada"
do
  local name = name .. "!"
  assert(name == "ada!")
end
name --> "ada"
```

## Multiple assignment

Lua evaluates every expression on the right before it assigns anything. That makes a swap work without a temporary variable:

```lua
local a, b = 1, 2
a, b = b, a
a --> 2
b --> 1
```

If there are more variables than values, the extra variables get `nil`. If there are more values, the extra values are dropped:

```lua
local first, second, third = 1, 2
third --> nil
local only = 1, 2, 3
only --> 1
```

The order in which Lua assigns is not defined. Do not write code that depends on it, for example `i, t[i] = i + 1, 20` with a changing `i`.

## Arithmetic

The arithmetic operators are `+`, `-`, `*`, `/`, `%`, `^` (power), and unary `-`. All of them work on doubles, and `/` never rounds to an integer:

```lua
7 / 2 --> 3.5
2 ^ 10 --> 1024
9 ^ 0.5 --> 3
-3 + 1 --> -2
```

The remainder `a % b` is defined as `a - math.floor(a / b) * b`. The result has the sign of `b`:

```lua
7 % 3 --> 1
-7 % 3 --> 2
7 % -3 --> -2
5.5 % 2 --> 1.5
```

## Comparison

`==` and `~=` compare without converting types. Values of different types are never equal. Tables, functions and coroutines are equal only when they are the same value in memory. Lua compares them by reference:

```lua
1 == 1.0 --> true
"1" == 1 --> false
{} == {} --> false
local t = {}
t == t --> true
```

The order operators `<`, `<=`, `>` and `>=` work on two numbers or on two strings. Strings compare byte by byte. Any other pair raises an error:

```lua
"apple" < "banana" --> true
"Z" < "a" --> true
"10" < "9" --> true
1 < "2" --> error: attempt to compare number with string
{} < {} --> error: attempt to compare two table values
```

## Logic: and, or, not

`and` and `or` use short-circuit evaluation: they stop as soon as the result is known. They return one of their operands, not always `true` or `false`.

- `a and b` returns `a` if `a` is false, otherwise `b`.
- `a or b` returns `a` if `a` is true, otherwise `b`.
- `not a` always returns `true` or `false`.

```lua
nil and 1 --> nil
false or "default" --> "default"
0 and "zero is true" --> "zero is true"
not nil --> true
not 0 --> false
```

The idiom `x = x or default` sets a default when `x` is `nil` or `false`:

```lua
local function connect(options)
  options = options or {}
  return options.host or "localhost", options.port or 8080
end

connect() --> "localhost", 8080
connect({port = 9000}) --> "localhost", 9000
```

The idiom `cond and a or b` works as a ternary only when `a` is true. If `a` is `nil` or `false`, you always get `b`:

```lua
local verbose = true
(verbose and "loud" or "quiet") --> "loud"
(verbose and false or "quiet") --> "quiet"
```

## Length and concatenation

`#` gives the length of a string in bytes, or the length of a list. `..` joins strings, and converts numbers:

```lua
#"hello" --> 5
#{10, 20, 30} --> 3
"v" .. 5 .. "." .. 1 --> "v5.1"
```

Write a space between a number and `..`. The text `5..` is read as a malformed number.

## Precedence

From the lowest precedence to the highest:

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

Power binds tighter than a unary minus on its left, and `..` groups from the right:

```lua
-2 ^ 2 --> -4
2 ^ 3 ^ 2 --> 512
1 + 2 * 3 --> 7
1 .. 2 == "12" --> true
not 1 == 2 --> false
```

The last line is `(not 1) == 2`, which compares `false` with `2`. Use parentheses when in doubt.

Next: [Tables](tables.md).
