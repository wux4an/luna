---
title: Metatables and objects
order: 90
---

# Metatables and objects

By the end of this page you can change how tables behave with metatables, and write classes with inheritance. Lua has no classes: a table with a metatable is enough to build objects.

## Metatables

A metatable is a table whose fields, the metamethods, Lua reads when an operation needs them. `setmetatable(t, mt)` sets it and returns `t`. `getmetatable(t)` reads it. Many tables can share one metatable.

```lua
local t = {}
local mt = {}
setmetatable(t, mt) == t --> true
getmetatable(t) == mt --> true
```

## Index and newindex

When you read a key that a table lacks, Lua uses the `__index` of its metatable: a table to read from, or a function called with the table and the key. `__newindex` runs when you assign to a key that the table lacks. `rawget` and `rawset` skip the metamethods; use them inside one so it does not trigger itself:

```lua
local defaults = {host = "localhost", port = 8080}
local config = setmetatable({port = 9000}, {__index = defaults})
config.port --> 9000
config.host --> "localhost"
rawget(config, "host") --> nil

local settings = setmetatable({mode = "fast"}, {
  __newindex = function(t, key, value) error("unknown setting: " .. key, 2) end,
})
settings.mode = "slow"
local ok, err = pcall(function() settings.speed = 1 end)
err:match("unknown setting: speed") --> "unknown setting: speed"
```

## Operators

`__add`, `__sub`, `__mul`, `__div`, `__mod`, `__pow`, `__unm` and `__concat` define operators. `__lt` and `__le` define `<` and `<=`, and need both operands to be tables. `__tostring` changes `tostring` and `print`. `__call` makes a table callable and receives the table first:

```lua
local Point = {}
Point.__index = Point
Point.__add = function(a, b) return Point.new(a.x + b.x, a.y + b.y) end
Point.__lt = function(a, b) return a.x < b.x end
Point.__tostring = function(p) return ("(%d, %d)"):format(p.x, p.y) end
Point.__call = function(p, k) return p.x * k end

function Point.new(x, y)
  return setmetatable({x = x, y = y}, Point)
end

tostring(Point.new(3, 4) + Point.new(1, 1)) --> "(4, 5)"
Point.new(1, 0) < Point.new(2, 0) --> true
Point.new(3, 4)(2) --> 6
```

## Equality

`__eq` runs for `==` only when both operands are tables and both metatables have the same `__eq` function. The result is converted to a boolean. Otherwise `==` compares by reference:

```lua
local function same_id(a, b) return a.id == b.id end
local first = setmetatable({id = 7}, {__eq = same_id})
local second = setmetatable({id = 7}, {__eq = same_id})
local third = setmetatable({id = 7}, {__eq = function(a, b) return a.id == b.id end})

first == second --> true
first == third --> false
```

## Protection and weak tables

A `__metatable` field is what `getmetatable` returns, and `setmetatable` then raises an error. A `__mode` field makes a table weak: `"k"` for keys, `"v"` for values, `"kv"` for both. A weak reference does not keep a table alive; strings, numbers and booleans are never removed:

```lua
local locked = setmetatable({}, {__metatable = "locked"})
getmetatable(locked) --> "locked"
setmetatable(locked, {}) --> error: cannot change a protected metatable

local cache = setmetatable({}, {__mode = "v"})
cache.report = {rows = 1000}
collectgarbage()
cache.report --> nil
```

## What Lua 5.1 does not support

- `__len` on a table is ignored: `#t` counts the table itself. It works only for userdata.
- `__gc` works only for userdata.
- `__pairs` does not exist: `pairs` always uses `next`.
- `__eq`, `__lt` and `__le` never run for operands of different types.

## Classes and inheritance

A class is a table that holds the methods and is its own `__index`. The constructor gives a fresh table the class as its metatable, and `p:method()` passes `p` as `self`. For a subclass, make the parent the `__index` of the subclass; a method the subclass lacks is found in the parent, and a subclass method can call the parent's directly:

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
rawget(rex, "sleep") --> nil
```

[`@std.class`](../std/data.md) builds classes with inheritance, `super` calls and typed fields, so you do not write this by hand.

Next: [Coroutines](coroutines.md).
