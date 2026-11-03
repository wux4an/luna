---
title: Metatables and objects
order: 70
---

# Metatables and objects

Lua has no classes. A table with a metatable behaves differently from a plain table, and that is enough to build objects. A metatable is a table with fields that Lua reads when an operation needs them. Those fields are called metamethods.

`__index` is the most used one. When you read a key the table does not have, Lua looks for it in `__index`. Put the methods in a table, and make it the `__index` of the objects:

```lua
local Point = {}
Point.__index = Point

function Point.new(x, y)
  return setmetatable({ x = x, y = y }, Point)
end

function Point:length2()
  return self.x * self.x + self.y * self.y
end

local p = Point.new(3, 4)
p:length2() --> 25
rawget(p, "length2") --> nil
```

The object has no field `length2`. When `p` lacks a key, Lua looks in `__index`, which is `Point`, and finds the function there. `p:length2()` calls that function with `p` as `self`.

## Operators

Metamethods such as `__add`, `__eq`, `__lt`, `__concat` and `__tostring` change what operators and `tostring` do with your tables:

```lua
local Point = {}
Point.__index = Point
Point.__add = function(a, b) return Point.new(a.x + b.x, a.y + b.y) end
Point.__eq = function(a, b) return a.x == b.x and a.y == b.y end
Point.__tostring = function(p) return ("(%d, %d)"):format(p.x, p.y) end

function Point.new(x, y)
  return setmetatable({x = x, y = y}, Point)
end

local sum = Point.new(3, 4) + Point.new(1, 1)
tostring(sum) --> "(4, 5)"
sum == Point.new(4, 5) --> true
```

Lua 5.1 calls `__eq` only when both operands are tables, or both are userdata. For any other pair, `==` is `false`.

## Inheritance

To build a subclass, give the class its own metatable that points to the parent. Then a method that the subclass lacks is found in the parent:

```lua
local Animal = {}
Animal.__index = Animal

function Animal.new(name)
  return setmetatable({ name = name }, Animal)
end

function Animal:speak() return self.name .. " makes a sound" end

function Animal:sleep() return self.name .. " sleeps" end

local Dog = setmetatable({}, { __index = Animal })
Dog.__index = Dog

function Dog.new(name)
  return setmetatable({ name = name }, Dog)
end

function Dog:speak() return self.name .. " barks" end

Dog.new("Rex"):speak() --> "Rex barks"
Dog.new("Rex"):sleep() --> "Rex sleeps"
```

[`@std.class`] builds classes with inheritance, `super` calls and typed fields, so you do not write this by hand.

## Calls and default values

`__call` makes a table callable. `__index` can also be a function, which computes a missing value:

```lua
local counter = setmetatable({n = 0}, {
  __call = function(self, step)
    self.n = self.n + (step or 1)
    return self.n
  end,
})
counter() --> 1
counter(5) --> 6

local defaults = setmetatable({}, {__index = function() return "default" end})
defaults.missing --> "default"
rawget(defaults, "missing") --> nil
```

`rawget` and `rawset` read and write a table without its metamethods. Use them inside a metamethod, so that it does not call itself.

Next: [Coroutines](coroutines.md).
