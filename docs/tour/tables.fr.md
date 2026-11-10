---
title: Tables
order: 30
---

# Tables

À la fin de cette page, vous savez construire des tables sous forme de listes et d'enregistrements, les parcourir et utiliser les fonctions de `table`. La table est la seule structure de données de Lua : listes, enregistrements, ensembles et modules sont tous des tables.

## Constructeurs

Les éléments sans clé forment la partie liste et reçoivent les clés 1, 2, 3. `name = value` affecte un champ d'enregistrement. `[expression] = value` affecte n'importe quelle clé. Séparez les éléments par `,` ou `;` ; un séparateur après le dernier élément est accepté :

```lua
local server = {
  "alpha",
  "beta",
  host = "example.com",
  ["max-conn"] = 100,
  [8080] = "http-alt",
}
server[2] --> "beta"
server.host --> "example.com"
server["max-conn"] --> 100
```

## Lire, écrire et supprimer

`t.name` équivaut à `t["name"]`. Une clé absente donne `nil`, et affecter `nil` supprime la clé :

```lua
local ages = {ada = 36, alan = 41}
ages.grace = 45
ages.alan = nil
ages.grace --> 45
ages.alan --> nil
ages.who --> nil
```

## Clés

Une clé peut être n'importe quelle valeur, sauf `nil` et `NaN`, qui lèvent une erreur. Les nombres sont des clés par leur valeur : `1` et `1.0` désignent la même clé, mais `"1"` en désigne une autre :

```lua
local t = {}
t[1] = "number"
t["1"] = "string"
t[1.0] --> "number"
rawset(t, nil, 1) --> error: table index is nil
```

## Les tables sont des références

L'affectation et le passage d'arguments copient la référence, pas la table. Deux tables ne sont égales que si ce sont la même table :

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
{1, 2} == {1, 2} --> false
```

Pour copier une table, copiez ses champs dans une boucle. La copie est superficielle : les tables imbriquées restent partagées. [`@std.tablex`](../std/data.md) propose `copy` avec une option de copie profonde.

```lua
local function copy(t)
  local out = {}
  for k, v in pairs(t) do out[k] = v end
  return out
end

local original = {name = "ada", langs = {"Lua"}}
local clone = copy(original)
clone.name = "grace"
original.name --> "ada"
clone.langs == original.langs --> true
```

## Listes et opérateur de longueur

Lua compte à partir de 1. `#` donne la longueur d'une liste :

```lua
local primes = {2, 3, 5, 7}
primes[0] --> nil
primes[#primes + 1] = 11
#primes --> 5
```

`#` n'est défini que pour une liste sans trous (aucun `nil` entre le premier et le dernier élément). Avec un trou, il peut renvoyer n'importe quelle bordure. Gardez le compte dans un champ à vous, stockez `false` là où une valeur manque, ou utilisez `table.maxn(t)`, qui parcourt toute la table :

```lua
local sparse = {}
sparse[1] = "a"
sparse[5] = "e"
table.maxn(sparse) --> 5
```

## Parcourir avec ipairs, pairs et next

`ipairs` parcourt 1, 2, 3 dans l'ordre et s'arrête au premier `nil`. `pairs` parcourt toutes les clés dans un ordre quelconque : triez les clés quand l'ordre compte. Pendant une boucle `pairs`, vous pouvez modifier ou supprimer des champs, mais ajouter une clé a un effet non défini :

```lua
local ages = {ada = 36, alan = 41, grace = 45}
local names = {}
for name in pairs(ages) do names[#names + 1] = name end
table.sort(names)
table.concat(names, ", ") --> "ada, alan, grace"
```

`next(t)` renvoie la première clé et sa valeur, ou `nil` pour une table vide :

```lua
next({}) == nil --> true
next({ada = 36}) --> "ada", 36
```

## Insérer, supprimer, joindre

`table.insert(t, v)` ajoute en fin de liste, et `table.insert(t, pos, v)` insère à la position `pos` en décalant d'un rang les éléments suivants. `table.remove(t)` supprime le dernier élément, et `table.remove(t, pos)` supprime l'élément en position `pos` en ramenant d'un rang les éléments suivants. `table.concat(t, sep)` joint des chaînes et des nombres :

```lua
local queue = {"b", "c"}
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
```

## Tri

`table.sort` trie sur place avec `<`, ou avec une fonction qui indique quand `a` passe avant `b`. Le tri n'est pas stable, et la fonction doit définir un ordre strict (`<`, pas `<=`) :

```lua
local users = {{name = "grace", age = 45}, {name = "ada", age = 36}}
table.sort(users, function(a, b) return a.age < b.age end)
users[1].name --> "ada"
```

## Dépaquetage

En Lua 5.1, la fonction est la globale `unpack`, et non `table.unpack`. Les arguments facultatifs donnent la première et la dernière position :

```lua
unpack({"a", "b", "c"}) --> "a", "b", "c"
unpack({"a", "b", "c"}, 2, 3) --> "b", "c"
```

Suite : [Fonctions](functions.md).
