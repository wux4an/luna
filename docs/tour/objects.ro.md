---
title: Metatabele și obiecte
order: 70
---

# Metatabele și obiecte

Lua nu are clase. Un tabel cu o metatabelă se comportă altfel decât un tabel simplu, iar asta este suficient ca să construiești obiecte. O metatabelă este un tabel cu câmpuri pe care Lua le citește când o operație are nevoie de ele. Aceste câmpuri se numesc metametode.

`__index` este cel mai folosit. Când citești o cheie pe care tabelul nu o are, Lua o caută în `__index`. Pune metodele într-un tabel și fă-l `__index` al obiectelor:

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

Obiectul nu are câmpul `length2`. Când `p` nu are o cheie, Lua caută în `__index`, adică `Point`, și găsește funcția acolo. `p:length2()` apelează funcția aceea cu `p` ca `self`.

## Operatori

Metametode precum `__add`, `__eq`, `__lt`, `__concat` și `__tostring` schimbă ce fac operatorii și `tostring` cu tabelele tale:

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

Lua 5.1 apelează `__eq` doar când ambii operanzi sunt tabele, sau ambii sunt userdata. Pentru orice altă pereche, `==` este `false`.

## Moștenire

Ca să construiești o subclasă, dă clasei propria ei metatabelă care indică spre părinte. Apoi o metodă pe care subclasa nu o are se găsește în părinte:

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

[`@std.class`] construiește clase cu moștenire, apeluri `super` și câmpuri tipizate, deci nu le scrii de mână.

## Apeluri și valori implicite

`__call` face un tabel apelabil. `__index` poate fi și o funcție, care calculează o valoare lipsă:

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

`rawget` și `rawset` citesc și scriu un tabel fără metametodele lui. Folosește-le în interiorul unei metametode, ca aceasta să nu se apeleze pe ea însăși.

Urmează: [Corutine](coroutines.md).
