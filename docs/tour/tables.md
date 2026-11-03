---
title: Tables
order: 20
---

# Tables

A table is the only data structure in Lua. It works as a list, a record, a dictionary or an object. You write a table with braces, and you read a field with a dot or with square brackets:

```lua
local ages = {ada = 36, alan = 41}
ages.ada --> 36
ages["alan"] --> 41
ages.grace --> nil
```

A missing key gives `nil`. Writing `nil` into a key removes it.

## Lists

A list is a table with the keys 1, 2, 3 and so on. Lua counts from 1. The `#` operator gives the length of a list:

```lua
local primes = {2, 3, 5, 7}
primes[1] --> 2
primes[0] --> nil
#primes --> 4
```

Use `table.insert` to add a value, and `table.remove` to take one out. Both work on the end of the list when you give no position:

```lua
local queue = { "b", "c" }
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
table.concat(queue, ", ") --> "b, c"
```

To sort a list, pass `table.sort` a function that says when one value comes first:

```lua
local scores = { 72, 95, 88 }
table.sort(scores, function(a, b) return a > b end)
table.concat(scores, " ") --> "95 88 72"
```

## Loops over a table

`ipairs` visits the keys 1, 2, 3 in order, and stops at the first `nil`. `pairs` visits every key, in no fixed order. Sort the keys yourself when the order matters:

```lua
local primes = {2, 3, 5, 7}
local total = 0
for _, n in ipairs(primes) do total = total + n end
total --> 17

local ages = {ada = 36, alan = 41}
local keys = {}
for key in pairs(ages) do keys[#keys + 1] = key end
table.sort(keys)
table.concat(keys, ", ") --> "ada, alan"
```

## Tables are references

Assigning a table copies the reference, not the contents. Both names see the same table:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
a == b --> true
{1, 2} == {1, 2} --> false
```

Two tables are equal only when they are the same table. To copy a table, write a loop. [`@std.tablex`] has `copy`, and `copy(t, {deep = true})` also copies the tables inside.

## Nested tables

A table can hold other tables. Read a nested field by chaining the keys:

```lua
local people = {{name = "Ada", langs = {"Lua", "C"}}}
people[1].langs[2] --> "C"
#people[1].langs --> 2
```

## Unpacking a list

In Lua 5.1 the function is called `unpack`, not `table.unpack`. It returns the values of a list as several results:

```lua
unpack({ "a", "b" }) --> "a", "b"
```

Next: [Functions and closures](functions.md).
