---
title: Metatabelle e oggetti
order: 70
---

# Metatabelle e oggetti

Lua non ha classi. Una tabella con una metatabella si comporta in modo diverso da una tabella semplice, e questo basta per costruire oggetti. Una metatabella è una tabella con campi che Lua legge quando un'operazione ne ha bisogno. Questi campi si chiamano metametodi.

`__index` è quello più usato. Quando leggi una chiave che la tabella non ha, Lua la cerca in `__index`. Metti i metodi in una tabella, e falla diventare il `__index` degli oggetti:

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

L'oggetto non ha il campo `length2`. Quando `p` non ha una chiave, Lua guarda in `__index`, cioè `Point`, e trova lì la funzione. `p:length2()` chiama quella funzione con `p` come `self`.

## Operatori

I metametodi come `__add`, `__eq`, `__lt`, `__concat` e `__tostring` cambiano il comportamento degli operatori e di `tostring` sulle tue tabelle:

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

Lua 5.1 chiama `__eq` solo quando entrambi gli operandi sono tabelle, o entrambi sono userdata. Per ogni altra coppia, `==` è `false`.

## Ereditarietà

Per costruire una sottoclasse, dai alla classe una propria metatabella che punta al genitore. Così un metodo che la sottoclasse non ha si trova nel genitore:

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

[`@std.class`] costruisce classi con ereditarietà, chiamate `super` e campi tipizzati, così non le scrivi a mano.

## Chiamate e valori predefiniti

`__call` rende una tabella richiamabile come funzione. `__index` può anche essere una funzione, che calcola un valore mancante:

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

`rawget` e `rawset` leggono e scrivono una tabella senza i suoi metametodi. Usali dentro un metametodo, così non chiama se stesso.

Avanti: [Coroutine](coroutines.md).
