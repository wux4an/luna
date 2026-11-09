---
title: Métatables et objets
order: 70
---

# Métatables et objets

Lua n'a pas de classes. Une table avec une métatable se comporte autrement qu'une table ordinaire, et cela suffit pour construire des objets. Une métatable est une table dont les champs sont lus par Lua quand une opération en a besoin. Ces champs s'appellent des métaméthodes.

`__index` est la plus utilisée. Quand vous lisez une clé que la table n'a pas, Lua la cherche dans `__index`. Rangez les méthodes dans une table, et faites-en le `__index` des objets :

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

L'objet n'a pas de champ `length2`. Quand `p` n'a pas une clé, Lua la cherche dans `__index`, qui est `Point`, et y trouve la fonction. `p:length2()` appelle cette fonction avec `p` comme `self`.

## Opérateurs

Les métaméthodes comme `__add`, `__eq`, `__lt`, `__concat` et `__tostring` modifient ce que les opérateurs et `tostring` font avec vos tables :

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

Lua 5.1 n'appelle `__eq` que lorsque les deux opérandes sont des tables, ou les deux des userdata. Pour toute autre paire, `==` vaut `false`.

## Héritage

Pour construire une sous-classe, donnez à la classe sa propre métatable qui pointe vers le parent. Une méthode que la sous-classe n'a pas est alors trouvée dans le parent :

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

[`@std.class`] construit des classes avec héritage, des appels `super` et des champs typés, pour que vous n'ayez pas à l'écrire à la main.

## Appels et valeurs par défaut

`__call` rend une table appelable. `__index` peut aussi être une fonction, qui calcule une valeur manquante :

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

`rawget` et `rawset` lisent et écrivent une table sans ses métaméthodes. Utilisez-les dans une métaméthode, pour qu'elle ne s'appelle pas elle-même.

Suite : [Coroutines](coroutines.md).
