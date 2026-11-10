---
title: Functions
order: 40
---

# Functions

By the end of this page you can define functions in every form, return and receive several values, write functions with a variable number of arguments, and use closures and methods.

## Defining functions

A function is a value, like a number or a string. Three forms define one:

```lua
local function square(x) return x * x end
local cube = function(x) return x * x * x end
local math2 = {}
function math2.double(x) return x * 2 end

square(4) --> 16
cube(2) --> 8
math2.double(21) --> 42
```

`function name() end` is shorthand for `name = function() end`. It assigns to a global unless `name` is a local variable already, or a field such as `math2.double`.

Because functions are values, you can store them in tables, pass them as arguments and return them:

```lua
local function apply(fn, value) return fn(value) end
apply(string.upper, "lua") --> "LUA"
apply(function(n) return n + 1 end, 41) --> 42
```

## Recursion needs local function

In `local function f`, the name `f` is visible inside the body, so the function can call itself. With `local f = function`, the name does not exist yet in the body:

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Parameters

Lua does not check the number of arguments. A missing parameter is `nil`. An extra argument is dropped:

```lua
local function greet(name, greeting)
  return (greeting or "Hello") .. ", " .. name
end
greet("Ada") --> "Hello, Ada"
greet("Ada", "Hi", "ignored") --> "Hi, Ada"
```

## Several results

A function can return any number of values. Take them with several variables:

```lua
local function minmax(a, b)
  return math.min(a, b), math.max(a, b)
end
local low, high = minmax(7, 3)
low --> 3
high --> 7
```

## How many values you get

A call that is the last expression in a list gives all its values. In any other place, a call gives exactly one value. Parentheses cut a call to one value:

```lua
local function three() return 1, 2, 3 end

#{three()} --> 3
#{three(), three()} --> 4
#{three(), 10} --> 2
#{(three())} --> 1
select("#", three(), three()) --> 4
(three()) --> 1
```

A function with no `return` gives zero values. That is different from returning `nil`:

```lua
local function nothing() end
local function nil_value() return nil end
select("#", nothing()) --> 0
select("#", nil_value()) --> 1
```

## Variable arguments

`...` in a parameter list collects the extra arguments. Inside the function, `...` expands to all of them. `select("#", ...)` counts them, including `nil`s. `select(n, ...)` returns the arguments from position n on:

```lua
local function describe(...)
  return select("#", ...), (select(2, ...))
end
describe("a", "b", "c") --> 3, "b"
describe() --> 0, nil
```

`{...}` makes a list of the arguments. With `nil` in the middle the length of that list is not reliable, so keep the count in a field:

```lua
local function pack(...)
  return {n = select("#", ...), ...}
end
local args = pack("ada", nil, 8080)
args.n --> 3
args[3] --> 8080
```

Lua 5.1 has no `table.pack`. In a function, `arg` is not the list of extra arguments (Lua 5.0 did that). Only `...` is. The global `arg` holds the command line of the script.

## Closures

A function keeps access to the local variables of the code that created it. Those variables are called upvalues. Each call of the maker creates its own variables:

```lua
local function make_counter()
  local n = 0
  return function()
    n = n + 1
    return n
  end
end

local next_id = make_counter()
next_id() --> 1
next_id() --> 2
make_counter()() --> 1
```

A loop creates a fresh loop variable on every iteration, so closures made in a loop do not share it:

```lua
local fns = {}
for i = 1, 3 do
  fns[i] = function() return i end
end
fns[1]() --> 1
fns[3]() --> 3
```

## Tail calls

A call in the form `return f(args)` is a tail call. It reuses the current stack frame, so a function can call itself a million times without overflowing the stack. A call like `return 1 + f(args)` is not a tail call:

```lua
local function sum(n, total)
  if n == 0 then return total end
  return sum(n - 1, total + n)
end
sum(1000000, 0) --> 500000500000
```

## Methods and self

A call `t:name(args)` is shorthand for `t.name(t, args)`, and `t` is evaluated once. A definition `function t:name()` adds the hidden first parameter `self`:

```lua
local account = {balance = 10}

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
account.deposit(5) --> error: attempt to index local 'self'
```

Using `.` where you meant `:` is a common mistake: the table is not passed, and `self` gets the wrong value.

## Calls without parentheses

If the only argument is a string literal or a table constructor, you can leave out the parentheses. The table form is the usual way to give named arguments:

```lua
local function connect(options)
  return options.host .. ":" .. options.port
end
connect{host = "example.com", port = 8080} --> "example.com:8080"

local function shout(text) return text:upper() end
shout"hello" --> "HELLO"
```

Next: [Control flow](control.md).
