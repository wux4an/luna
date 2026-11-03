---
title: Functions and closures
order: 30
---

# Functions and closures

A function is a value. You can store it in a variable, pass it to another function or return it. A function call with too few arguments gives `nil` for the missing ones. Extra arguments are dropped.

```lua
local function square(x) return x * x end
square(4) --> 16
square(4, "ignored") --> 16
```

## Several results

A function can return more than one value. The caller takes them with several variables, or gets all of them as arguments of another call:

```lua
local function minmax(a, b)
  return math.min(a, b), math.max(a, b)
end
minmax(7, 3) --> 3, 7
```

## Variable arguments

`...` stands for every argument that the caller passed. Count them with `select("#", ...)`. Lua 5.1 has no `table.pack`, so put them in a table with `{...}` when you need a list:

```lua
local function count(...)
  return select("#", ...)
end
count(1, nil, 3) --> 3
count() --> 0
```

## Closures

A function keeps the variables it uses, even after the code that made it has returned. Each call of the maker gets its own copy of the variable:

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

## Functions as arguments

Pass a function to another function to choose what it does:

```lua
local function map(list, fn)
  local out = {}
  for i, v in ipairs(list) do out[i] = fn(v) end
  return out
end

local doubled = map({ 1, 2, 3 }, function(x) return x * 2 end)
table.concat(doubled, " ") --> "2 4 6"
```

## Recursion

A local function can call itself. Declare it with `local function`, so the name is visible inside its own body:

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Methods

A method is a function in a table that receives the table as its first argument, named `self`. The colon syntax does that for you:

```lua
local account = { balance = 10 }

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
```

Next: [Control flow and loops](control.md).
