---
title: Tables
order: 30
---

# Tables

By the end of this page you can build tables as lists and records, loop over them, and use the `table` functions. The table is the only data structure in Lua: lists, records, sets and modules are all tables.

## Constructors

Items without a key form the list part and get the keys 1, 2, 3. `name = value` sets a record field. `[expression] = value` sets any key. Separate items with `,` or `;`; a separator after the last item is allowed:

```lua
local server = {
  "alpha",
  "beta",
  host = "example.com",
  ["max-conn"] = 100,
  [8080] = "http-alt",
}
server[2] --> "beta"
server.host --> "example.com"
server["max-conn"] --> 100
```

## Reading, writing and removing

`t.name` is the same as `t["name"]`. A missing key gives `nil`, and assigning `nil` removes the key:

```lua
local ages = {ada = 36, alan = 41}
ages.grace = 45
ages.alan = nil
ages.grace --> 45
ages.alan --> nil
ages.who --> nil
```

## Keys

A key can be any value except `nil` and `NaN`, which raise an error. Numbers are keys by value, so `1` and `1.0` are the same key, but `"1"` is another:

```lua
local t = {}
t[1] = "number"
t["1"] = "string"
t[1.0] --> "number"
rawset(t, nil, 1) --> error: table index is nil
```

## Tables are references

Assignment and argument passing copy the reference, not the table. Two tables are equal only when they are the same table:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
{1, 2} == {1, 2} --> false
```

To copy a table, copy its fields in a loop. The copy is shallow: nested tables stay shared. [`@std.tablex`](../std/data.md) has `copy` with a deep option.

```lua
local function copy(t)
  local out = {}
  for k, v in pairs(t) do out[k] = v end
  return out
end

local original = {name = "ada", langs = {"Lua"}}
local clone = copy(original)
clone.name = "grace"
original.name --> "ada"
clone.langs == original.langs --> true
```

## Lists and the length operator

Lua counts from 1. `#` gives the length of a list:

```lua
local primes = {2, 3, 5, 7}
primes[0] --> nil
primes[#primes + 1] = 11
#primes --> 5
```

`#` is defined only for a list without holes (no `nil` between the first and the last item). With a hole, it can return any border. Keep the count in a field of your own, store `false` where a value is missing, or use `table.maxn(t)`, which scans the whole table:

```lua
local sparse = {}
sparse[1] = "a"
sparse[5] = "e"
table.maxn(sparse) --> 5
```

## Looping with ipairs, pairs and next

`ipairs` visits 1, 2, 3 in order and stops at the first `nil`. `pairs` visits every key in no fixed order, so sort the keys when order matters. During a `pairs` loop you can change or remove fields, but adding a key is undefined:

```lua
local ages = {ada = 36, alan = 41, grace = 45}
local names = {}
for name in pairs(ages) do names[#names + 1] = name end
table.sort(names)
table.concat(names, ", ") --> "ada, alan, grace"
```

`next(t)` returns the first key and value, or `nil` for an empty table:

```lua
next({}) == nil --> true
next({ada = 36}) --> "ada", 36
```

## Inserting, removing, joining

`table.insert(t, v)` appends, and `table.insert(t, pos, v)` shifts later items up. `table.remove(t)` removes the last item, and `table.remove(t, pos)` shifts later items down. `table.concat(t, sep)` joins strings and numbers:

```lua
local queue = {"b", "c"}
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
```

## Sorting

`table.sort` sorts in place with `<`, or with a function that tells when `a` goes before `b`. The sort is not stable, and the function must be a strict order (`<`, not `<=`):

```lua
local users = {{name = "grace", age = 45}, {name = "ada", age = 36}}
table.sort(users, function(a, b) return a.age < b.age end)
users[1].name --> "ada"
```

## Unpacking

In Lua 5.1 the function is the global `unpack`, not `table.unpack`. Optional arguments give the first and last position:

```lua
unpack({"a", "b", "c"}) --> "a", "b", "c"
unpack({"a", "b", "c"}, 2, 3) --> "b", "c"
```

Next: [Functions](functions.md).
