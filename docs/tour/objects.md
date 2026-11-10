---
title: Metatables and objects
order: 90
---

# Metatables and objects

By the end of this page you can change how tables behave with metatables, and you can write classes with inheritance. Lua has no classes. A table with a metatable behaves differently from a plain table, and that is enough to build objects.

## Metatables and metamethods

A metatable is a table with fields that Lua reads when an operation needs them. Those fields are called metamethods, and their names start with two underscores. `setmetatable(t, mt)` sets the metatable of `t` and returns `t`. `getmetatable(t)` reads it:

```lua
local t = {}
local mt = {}
setmetatable(t, mt) == t --> true
getmetatable(t) == mt --> true
getmetatable({}) --> nil
```

A table has one metatable, and many tables can share one.

## Index: fields that are not there

When you read a key that a table does not have, Lua looks at the `__index` field of its metatable. If `__index` is a table, Lua reads the key from that table. If it is a function, Lua calls it with the table and the key:

```lua
local defaults = {host = "localhost", port = 8080}
local config = setmetatable({port = 9000}, {__index = defaults})
config.port --> 9000
config.host --> "localhost"
rawget(config, "host") --> nil

local counts = setmetatable({}, {__index = function(t, key) return 0 end})
counts.apples --> 0
```

`rawget(t, k)` and `rawset(t, k, v)` read and write without metamethods. `rawequal(a, b)` compares without `__eq`. Use them inside a metamethod, so that it does not trigger itself.

## Newindex: writing missing fields

`__newindex` runs when you assign to a key that the table does not have. It does not run for a key that exists. Use it to guard a table or to record writes:

```lua
local settings = setmetatable({mode = "fast"}, {
  __newindex = function(t, key, value)
    error("unknown setting: " .. key, 2)
  end,
})
settings.mode = "slow"
settings.mode --> "slow"
local ok, err = pcall(function() settings.speed = 1 end)
ok --> false
err:match("unknown setting: speed") --> "unknown setting: speed"
```

## Arithmetic and comparison

The metamethods `__add`, `__sub`, `__mul`, `__div`, `__mod`, `__pow`, `__unm` and `__concat` define operators for tables. `__lt` and `__le` define `<` and `<=`. `__tostring` changes what `tostring` and `print` show:

```lua
local Point = {}
Point.__index = Point
Point.__add = function(a, b) return Point.new(a.x + b.x, a.y + b.y) end
Point.__lt = function(a, b) return a.x < b.x end
Point.__tostring = function(p) return ("(%d, %d)"):format(p.x, p.y) end

function Point.new(x, y)
  return setmetatable({x = x, y = y}, Point)
end

local sum = Point.new(3, 4) + Point.new(1, 1)
tostring(sum) --> "(4, 5)"
Point.new(1, 0) < Point.new(2, 0) --> true
```

For `<`, both operands must be tables (or both userdata). A comparison between a number and a table raises an error, even when the table has `__lt`.

## Equality

`__eq` runs for `==` only when both operands are tables, and both have the same `__eq` function. Otherwise `==` compares by reference. The result is converted to a boolean. The value `other` has a function written separately, so Lua treats it as a different `__eq`:

```lua
local function same_id(a, b) return a.id == b.id end
local first = setmetatable({id = 7}, {__eq = same_id})
local second = setmetatable({id = 7}, getmetatable(first))
local other = setmetatable({id = 7}, {__eq = function(a, b) return a.id == b.id end})

first == second --> true
first == other --> false
first == 7 --> false
```

## Calling a table

`__call` makes a table callable. Lua passes the table first, and then the arguments:

```lua
local counter = setmetatable({n = 0}, {
  __call = function(self, step)
    self.n = self.n + (step or 1)
    return self.n
  end,
})
counter() --> 1
counter(5) --> 6
```

## Protected metatables

If the metatable has a `__metatable` field, `getmetatable` returns that value, and `setmetatable` raises an error:

```lua
local locked = setmetatable({}, {__metatable = "locked"})
getmetatable(locked) --> "locked"
setmetatable(locked, {}) --> error: cannot change a protected metatable
```

## Weak tables

The `__mode` field makes a table weak: `"k"` for weak keys, `"v"` for weak values, `"kv"` for both. A weak reference does not keep a value alive. After a collection, the entry disappears. Numbers, strings and booleans are never removed. This makes a cache that does not hold memory forever:

```lua
local cache = setmetatable({}, {__mode = "v"})
cache.report = {rows = 1000}
cache.limit = 5
collectgarbage()
cache.report --> nil
cache.limit --> 5
```

## What Lua 5.1 does not support

- `__len` on a table is ignored: `#t` always counts the table itself. It works only for userdata.
- `__gc` works only for userdata.
- `__pairs` and `__ipairs` do not exist. `pairs` always uses `next`.
- `__eq`, `__lt` and `__le` never run for operands of different types.

## Classes

A class is a table that holds the methods and is its own `__index`. A constructor creates a table and gives it the class as its metatable. The method call `p:length2()` passes `p` as `self`:

```lua
local Point = {}
Point.__index = Point

function Point.new(x, y)
  return setmetatable({x = x, y = y}, Point)
end

function Point:length2()
  return self.x * self.x + self.y * self.y
end

local p = Point.new(3, 4)
p:length2() --> 25
rawget(p, "length2") --> nil
```

The object has no field `length2`. Lua finds it through `__index`, which is `Point`.

## Inheritance

For a subclass, make the parent the `__index` of the subclass. A method that the subclass lacks is then found in the parent, through a chain of lookups. A subclass method can call the parent's method directly:

```lua
local Animal = {}
Animal.__index = Animal

function Animal.new(name)
  return setmetatable({name = name}, Animal)
end

function Animal:speak() return self.name .. " makes a sound" end
function Animal:sleep() return self.name .. " sleeps" end

local Dog = setmetatable({}, {__index = Animal})
Dog.__index = Dog

function Dog.new(name)
  return setmetatable(Animal.new(name), Dog)
end

function Dog:speak() return Animal.speak(self) .. ": woof" end

local rex = Dog.new("Rex")
rex:speak() --> "Rex makes a sound: woof"
rex:sleep() --> "Rex sleeps"
getmetatable(rex) == Dog --> true
```

[`@std.class`](../std/data.md) builds classes with inheritance, `super` calls and typed fields, so you do not write this by hand.

Next: [Coroutines](coroutines.md).
