---
title: Métatables et objets
order: 90
---

# Métatables et objets

À la fin de cette page, vous savez modifier le comportement des tables avec des métatables, et écrire des classes avec héritage. Lua n'a pas de classes : une table avec une métatable suffit pour construire des objets.

## Métatables

Une métatable est une table dont les champs, les métaméthodes, sont lus par Lua quand une opération en a besoin. `setmetatable(t, mt)` la définit et renvoie `t`. `getmetatable(t)` la lit. Plusieurs tables peuvent partager une même métatable.

```lua
local t = {}
local mt = {}
setmetatable(t, mt) == t --> true
getmetatable(t) == mt --> true
```

## Index et newindex

Quand vous lisez une clé qu'une table n'a pas, Lua utilise le `__index` de sa métatable : une table où lire, ou une fonction appelée avec la table et la clé. `__newindex` s'exécute quand vous affectez une clé que la table n'a pas. `rawget` et `rawset` ignorent les métaméthodes ; utilisez-les à l'intérieur de l'une d'elles pour qu'elle ne se déclenche pas elle-même :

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

## Opérateurs

`__add`, `__sub`, `__mul`, `__div`, `__mod`, `__pow`, `__unm` et `__concat` définissent des opérateurs. `__lt` et `__le` définissent `<` et `<=`, et exigent que les deux opérandes soient des tables. `__tostring` modifie `tostring` et `print`. `__call` rend une table appelable et reçoit la table en premier argument :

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

## Égalité

`__eq` ne s'exécute pour `==` que si les deux opérandes sont des tables et si leurs deux métatables ont la même fonction `__eq`. Le résultat est converti en booléen. Sinon, `==` compare les références :

```lua
local function same_id(a, b) return a.id == b.id end
local first = setmetatable({id = 7}, {__eq = same_id})
local second = setmetatable({id = 7}, {__eq = same_id})
local third = setmetatable({id = 7}, {__eq = function(a, b) return a.id == b.id end})

first == second --> true
first == third --> false
```

## Protection et tables faibles

Un champ `__metatable` est ce que renvoie `getmetatable`, et `setmetatable` lève alors une erreur. Un champ `__mode` rend une table faible : `"k"` pour les clés, `"v"` pour les valeurs, `"kv"` pour les deux. Une référence faible ne maintient pas une table en vie ; les chaînes, les nombres et les booléens ne sont jamais supprimés :

```lua
local locked = setmetatable({}, {__metatable = "locked"})
getmetatable(locked) --> "locked"
setmetatable(locked, {}) --> error: cannot change a protected metatable

local cache = setmetatable({}, {__mode = "v"})
cache.report = {rows = 1000}
collectgarbage()
cache.report --> nil
```

## Ce que Lua 5.1 ne prend pas en charge

- `__len` sur une table est ignoré : `#t` compte la table elle-même. Il ne fonctionne que pour les userdata.
- `__gc` ne fonctionne que pour les userdata.
- `__pairs` n'existe pas : `pairs` utilise toujours `next`.
- `__eq`, `__lt` et `__le` ne s'exécutent jamais pour des opérandes de types différents.

## Classes et héritage

Une classe est une table qui contient les méthodes et qui sert elle-même de `__index`. Le constructeur donne à une table neuve la classe comme métatable, et `p:method()` passe `p` comme `self`. Pour une sous-classe, faites du parent le `__index` de la sous-classe : une méthode absente de la sous-classe est trouvée dans le parent, et une méthode de la sous-classe peut appeler directement celle du parent :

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

[`@std.class`](../std/data.md) crée des classes avec héritage, appels à `super` et champs typés : vous n'avez donc pas à écrire tout cela à la main.

Suite : [Coroutines](coroutines.md).
