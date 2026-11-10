---
title: Metataules i objectes
order: 90
---

# Metataules i objectes

Al final d'aquesta pàgina sabràs canviar com es comporten les taules amb metataules, i escriure classes amb herència. Lua no té classes: una taula amb una metataula n'hi ha prou per construir objectes.

## Metataules

Una metataula és una taula els camps de la qual, els metamètodes, Lua els llegeix quan una operació els necessita. `setmetatable(t, mt)` l'assigna i retorna `t`. `getmetatable(t)` la llegeix. Moltes taules poden compartir una mateixa metataula:

```lua
local t = {}
local mt = {}
setmetatable(t, mt) == t --> true
getmetatable(t) == mt --> true
```

## Index i newindex

Quan llegeixes una clau que la taula no té, Lua usa el `__index` de la seva metataula: una taula d'on llegir, o una funció que es crida amb la taula i la clau. `__newindex` s'executa quan assignes una clau que la taula no té. `rawget` i `rawset` salten els metamètodes; usa'ls dins d'un d'ells per no activar-lo de nou:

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

## Operadors

`__add`, `__sub`, `__mul`, `__div`, `__mod`, `__pow`, `__unm` i `__concat` defineixen operadors. `__lt` i `__le` defineixen `<` i `<=`, i necessiten que els dos operands siguin taules. `__tostring` canvia `tostring` i `print`. `__call` fa que una taula sigui cridable i rep la taula com a primer argument:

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

## Igualtat

`__eq` s'executa per a `==` només quan els dos operands són taules i les dues metataules tenen la mateixa funció `__eq`. El resultat es converteix a booleà. Si no, `==` compara per referència:

```lua
local function same_id(a, b) return a.id == b.id end
local first = setmetatable({id = 7}, {__eq = same_id})
local second = setmetatable({id = 7}, {__eq = same_id})
local third = setmetatable({id = 7}, {__eq = function(a, b) return a.id == b.id end})

first == second --> true
first == third --> false
```

## Protecció i taules febles

Un camp `__metatable` és el que retorna `getmetatable`, i `setmetatable` llavors llança un error. Un camp `__mode` fa que una taula sigui feble: `"k"` per a les claus, `"v"` per als valors, `"kv"` per a tots dos. Una referència feble no manté viva una taula; les cadenes, els nombres i els booleans mai no s'eliminen:

```lua
local locked = setmetatable({}, {__metatable = "locked"})
getmetatable(locked) --> "locked"
setmetatable(locked, {}) --> error: cannot change a protected metatable

local cache = setmetatable({}, {__mode = "v"})
cache.report = {rows = 1000}
collectgarbage()
cache.report --> nil
```

## Què no admet Lua 5.1

- `__len` d'una taula s'ignora: `#t` compta la pròpia taula. Només funciona per a userdata.
- `__gc` només funciona per a userdata.
- `__pairs` no existeix: `pairs` sempre usa `next`.
- `__eq`, `__lt` i `__le` mai no s'executen per a operands de tipus diferent.

## Classes i herència

Una classe és una taula que conté els mètodes i és el seu propi `__index`. El constructor dona a una taula nova la classe com a metataula, i `p:method()` passa `p` com a `self`. Per a una subclasse, fes que el pare sigui el `__index` de la subclasse: un mètode que la subclasse no té es troba al pare, i un mètode de la subclasse pot cridar directament el del pare:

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

[`@std.class`](../std/data.md) construeix classes amb herència, crides a `super` i camps tipats, així que no cal escriure-les a mà.

Següent: [Corrutines](coroutines.md).
