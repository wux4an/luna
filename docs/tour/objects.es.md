---
title: Metatablas y objetos
order: 90
---

# Metatablas y objetos

Al terminar esta página podrás cambiar el comportamiento de las tablas con metatablas, y escribir clases con herencia. Lua no tiene clases: una tabla con una metatabla basta para construir objetos.

## Metatablas

Una metatabla es una tabla cuyos campos, los metamétodos, Lua los lee cuando una operación los necesita. `setmetatable(t, mt)` la asigna y devuelve `t`. `getmetatable(t)` la lee. Muchas tablas pueden compartir una metatabla.

```lua
local t = {}
local mt = {}
setmetatable(t, mt) == t --> true
getmetatable(t) == mt --> true
```

## `__index` y `__newindex`

Cuando lees una clave que una tabla no tiene, Lua usa el `__index` de su metatabla: una tabla de la que leer, o una función que se llama con la tabla y la clave. `__newindex` se ejecuta cuando asignas una clave que la tabla no tiene. `rawget` y `rawset` saltan los metamétodos; úsalos dentro de uno para que no se active a sí mismo:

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

## Operadores

`__add`, `__sub`, `__mul`, `__div`, `__mod`, `__pow`, `__unm` y `__concat` definen operadores. `__lt` y `__le` definen `<` y `<=`, y necesitan que ambos operandos sean tablas. `__tostring` cambia `tostring` y `print`. `__call` hace que una tabla se pueda llamar y recibe la tabla primero:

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

## Igualdad

`__eq` se ejecuta para `==` solo cuando ambos operandos son tablas y las dos metatablas tienen la misma función `__eq`. El resultado se convierte a booleano. En otro caso, `==` compara por referencia:

```lua
local function same_id(a, b) return a.id == b.id end
local first = setmetatable({id = 7}, {__eq = same_id})
local second = setmetatable({id = 7}, {__eq = same_id})
local third = setmetatable({id = 7}, {__eq = function(a, b) return a.id == b.id end})

first == second --> true
first == third --> false
```

## Protección y tablas débiles

Un campo `__metatable` es lo que devuelve `getmetatable`, y `setmetatable` entonces lanza un error. Un campo `__mode` vuelve débil una tabla: `"k"` para las claves, `"v"` para los valores, `"kv"` para ambos. Una referencia débil no mantiene viva una tabla; las cadenas, los números y los booleanos nunca se eliminan:

```lua
local locked = setmetatable({}, {__metatable = "locked"})
getmetatable(locked) --> "locked"
setmetatable(locked, {}) --> error: cannot change a protected metatable

local cache = setmetatable({}, {__mode = "v"})
cache.report = {rows = 1000}
collectgarbage()
cache.report --> nil
```

## Lo que Lua 5.1 no admite

- `__len` en una tabla se ignora: `#t` cuenta la tabla en sí. Solo funciona con userdata.
- `__gc` solo funciona con userdata.
- `__pairs` no existe: `pairs` siempre usa `next`.
- `__eq`, `__lt` y `__le` nunca se ejecutan para operandos de tipos distintos.

## Clases y herencia

Una clase es una tabla que contiene los métodos y es su propio `__index`. El constructor da a una tabla nueva la clase como metatabla, y `p:method()` pasa `p` como `self`. Para una subclase, haz que el padre sea el `__index` de la subclase: un método que la subclase no tiene se busca en el padre, y un método de la subclase puede llamar directamente al del padre:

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

[`@std.class`](../std/data.md) crea clases con herencia, llamadas a `super` y campos con tipo, así que no tienes que escribir esto a mano.

Siguiente: [Corrutinas](coroutines.md).
