---
title: Metataules i objectes
order: 70
---

# Metataules i objectes

Lua no té classes. Una taula amb una metataula es comporta de manera diferent d'una taula normal, i això basta per construir objectes. Una metataula és una taula amb camps que Lua llegeix quan una operació els necessita. Aquests camps s'anomenen metamètodes.

`__index` és el més usat. Quan llegiu una clau que la taula no té, Lua la busca a `__index`. Poseu els mètodes en una taula, i feu-la el `__index` dels objectes:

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

L'objecte no té el camp `length2`. Quan a `p` li falta una clau, Lua la busca a `__index`, que és `Point`, i hi troba la funció. `p:length2()` crida aquesta funció amb `p` com a `self`.

## Operadors

Els metamètodes com `__add`, `__eq`, `__lt`, `__concat` i `__tostring` canvien el que fan els operadors i `tostring` amb les vostres taules:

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

Lua 5.1 només crida `__eq` quan els dos operands són taules, o els dos són userdata. Per a qualsevol altre parell, `==` és `false`.

## Herència

Per construir una subclasse, doneu a la classe la seva pròpia metataula que apunti al pare. Després, un mètode que la subclasse no té es troba al pare:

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

[`@std.class`] construeix classes amb herència, crides a `super` i camps tipats, així que no cal escriure-ho a mà.

## Crides i valors per defecte

`__call` fa que una taula sigui invocable. `__index` també pot ser una funció, que calcula un valor que falta:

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

`rawget` i `rawset` llegeixen i escriuen una taula sense els seus metamètodes. Useu-los dins d'un metamètode, perquè no es cridi a si mateix.

Següent: [Corrutines](coroutines.md).
