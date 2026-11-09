---
title: Metatablas y objetos
order: 70
---

# Metatablas y objetos

Lua no tiene clases. Una tabla con una metatabla se comporta distinto de una tabla simple, y eso basta para construir objetos. Una metatabla es una tabla con campos que Lua lee cuando una operación los necesita. Esos campos se llaman metamétodos.

`__index` es el más usado. Cuando lees una clave que la tabla no tiene, Lua la busca en `__index`. Pon los métodos en una tabla, y hazla el `__index` de los objetos:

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

El objeto no tiene el campo `length2`. Cuando `p` no tiene una clave, Lua busca en `__index`, que es `Point`, y encuentra allí la función. `p:length2()` llama a esa función con `p` como `self`.

## Operadores

Los metamétodos como `__add`, `__eq`, `__lt`, `__concat` y `__tostring` cambian lo que hacen los operadores y `tostring` con tus tablas:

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

Lua 5.1 llama a `__eq` solo cuando los dos operandos son tablas, o los dos son userdata. Para cualquier otra pareja, `==` es `false`.

## Herencia

Para construir una subclase, dale a la clase su propia metatabla que apunte al padre. Así, un método que la subclase no tiene se encuentra en el padre:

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

[`@std.class`] construye clases con herencia, llamadas a `super` y campos tipados, así que no hace falta escribir esto a mano.

## Llamadas y valores por defecto

`__call` hace que una tabla sea invocable. `__index` también puede ser una función, que calcula un valor que falta:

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

`rawget` y `rawset` leen y escriben una tabla sin sus metamétodos. Úsalos dentro de un metamétodo, para que no se llame a sí mismo.

Siguiente: [Corrutinas](coroutines.md).
