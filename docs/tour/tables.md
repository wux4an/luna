---
title: Tables
order: 30
---

# Tables

By the end of this page you can build tables as lists and records, read and change them, loop over them, and use the `table` functions. The table is the only data structure in Lua. Lists, records, sets and modules are all tables.

## Constructors

Write a table with braces. Items without a key form the list part and get the keys 1, 2, 3 in order. Items with `name = value` form the record part. Write `[expression] = value` for a key that is not a plain name:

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
server[8080] --> "http-alt"
```

Separate items with `,` or `;`. A separator after the last item is allowed.

## Reading, writing and removing

Read and write a field with a dot, or with square brackets. A missing key gives `nil`. Assigning `nil` removes the key:

```lua
local ages = {ada = 36, alan = 41}
ages.ada --> 36
ages["alan"] --> 41
ages.grace --> nil
ages.grace = 45
ages.alan = nil
ages.grace --> 45
ages.alan --> nil
```

`t.name` is the same as `t["name"]`. Use brackets when the key is in a variable or is not a valid name:

```lua
local ages = {ada = 36}
local who = "ada"
ages[who] --> 36
ages.who --> nil
```

## Keys

A key can be any value except `nil` and `NaN`. Those two raise an error. Numbers are keys by value, so `1` and `1.0` are the same key. The string `"1"` is a different key:

```lua
local t = {}
t[1] = "number"
t["1"] = "string"
t[1.0] --> "number"
t["1"] --> "string"
rawset(t, nil, 1) --> error: table index is nil
```

Tables, functions and booleans work as keys too, and they are compared by reference.

## Tables are references

Assigning a table copies the reference, not the contents. Passing a table to a function does the same. Both names see the same table:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
a == b --> true
{1, 2} == {1, 2} --> false
```

To copy a table, create another one and copy the fields. This is a shallow copy: nested tables are still shared. [`@std.tablex`](../std/data.md) has `copy`, and `copy(t, {deep = true})` also copies the tables inside.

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

## Nested tables

A table can hold other tables. Chain the keys to reach a nested field:

```lua
local people = {{name = "Ada", langs = {"Lua", "C"}}}
people[1].langs[2] --> "C"
#people[1].langs --> 2
```

## Lists and the length operator

Lua counts from 1. The operator `#` gives the length of a list:

```lua
local primes = {2, 3, 5, 7}
primes[1] --> 2
primes[0] --> nil
#primes --> 4
primes[#primes + 1] = 11
#primes --> 5
```

The length is only defined for a list without holes, that is, without `nil` between the first and last item. For a table like `{1, nil, 3}`, `#` may return 1 or 3. Do not use it there. These choices work instead:

- Keep the count in a field of your own.
- Store `false` or a marker such as `"none"` where a value is missing.
- Use `table.maxn(t)`, which finds the largest positive numeric key by scanning the whole table.

```lua
local sparse = {}
sparse[1] = "a"
sparse[5] = "e"
table.maxn(sparse) --> 5
```

## Looping with ipairs and pairs

`ipairs` visits the keys 1, 2, 3 in order and stops at the first `nil`. `pairs` visits every key, in no fixed order. Sort the keys when the order matters:

```lua
local primes = {2, 3, 5, 7}
local total = 0
for _, n in ipairs(primes) do total = total + n end
total --> 17

local ages = {ada = 36, alan = 41, grace = 45}
local names = {}
for name in pairs(ages) do names[#names + 1] = name end
table.sort(names)
table.concat(names, ", ") --> "ada, alan, grace"
```

During a `pairs` loop you can change or remove existing fields. Adding a key in the loop has an undefined result.

`next(t)` is the function under `pairs`. It returns the first key and value, or `nil` for an empty table. That is the way to test whether a table is empty:

```lua
next({}) == nil --> true
next({ada = 36}) --> "ada", 36
```

## Inserting and removing

`table.insert(t, value)` appends. `table.insert(t, position, value)` shifts the later items up. `table.remove(t)` removes and returns the last item, and `table.remove(t, position)` shifts the later items down:

```lua
local queue = {"b", "c"}
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
table.concat(queue, ", ") --> "b, c"
```

## Joining and sorting

`table.concat(list, separator, first, last)` joins strings and numbers. It raises an error for any other value. `table.sort` sorts in place, with `<` by default. Pass a function that tells when `a` goes before `b`:

```lua
table.concat({1, 2.5, "x"}, "-") --> "1-2.5-x"
table.concat({"a", "b", "c"}, ",", 2, 3) --> "b,c"

local scores = {72, 95, 88}
table.sort(scores, function(a, b) return a > b end)
table.concat(scores, " ") --> "95 88 72"

local users = {{name = "grace", age = 45}, {name = "ada", age = 36}}
table.sort(users, function(a, b) return a.age < b.age end)
users[1].name --> "ada"
```

The sort is not stable: equal items can change their relative order. The comparison must be a strict order, so write `<` and not `<=`.

## Unpacking

In Lua 5.1 the function is the global `unpack`, not `table.unpack`. It returns the items of a list as separate values. Optional arguments give the first and last position:

```lua
unpack({"a", "b", "c"}) --> "a", "b", "c"
unpack({"a", "b", "c"}, 2, 3) --> "b", "c"
local host, port = unpack({"example.com", 8080})
port --> 8080
```

Next: [Functions](functions.md).
