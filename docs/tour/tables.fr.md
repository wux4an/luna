---
title: Tables
order: 20
---

# Tables

Une table est la seule structure de données de Lua. Elle sert de liste, d'enregistrement, de dictionnaire ou d'objet. Vous écrivez une table avec des accolades, et vous lisez un champ avec un point ou avec des crochets :

```lua
local ages = {ada = 36, alan = 41}
ages.ada --> 36
ages["alan"] --> 41
ages.grace --> nil
```

Une clé absente donne `nil`. Écrire `nil` dans une clé la supprime.

## Listes

Une liste est une table avec les clés 1, 2, 3, et ainsi de suite. Lua compte à partir de 1. L'opérateur `#` donne la longueur d'une liste :

```lua
local primes = {2, 3, 5, 7}
primes[1] --> 2
primes[0] --> nil
#primes --> 4
```

Utilisez `table.insert` pour ajouter une valeur, et `table.remove` pour en retirer une. Les deux agissent sur la fin de la liste quand vous ne donnez pas de position :

```lua
local queue = { "b", "c" }
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
table.concat(queue, ", ") --> "b, c"
```

Pour trier une liste, passez à `table.sort` une fonction qui dit quand une valeur passe avant une autre :

```lua
local scores = { 72, 95, 88 }
table.sort(scores, function(a, b) return a > b end)
table.concat(scores, " ") --> "95 88 72"
```

## Boucles sur une table

`ipairs` parcourt les clés 1, 2, 3 dans l'ordre, et s'arrête au premier `nil`. `pairs` parcourt chaque clé, dans un ordre non fixé. Triez vous-même les clés quand l'ordre compte :

```lua
local primes = {2, 3, 5, 7}
local total = 0
for _, n in ipairs(primes) do total = total + n end
total --> 17

local ages = {ada = 36, alan = 41}
local keys = {}
for key in pairs(ages) do keys[#keys + 1] = key end
table.sort(keys)
table.concat(keys, ", ") --> "ada, alan"
```

## Les tables sont des références

Affecter une table copie la référence, et non le contenu. Les deux noms voient la même table :

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
a == b --> true
{1, 2} == {1, 2} --> false
```

Deux tables sont égales seulement lorsque ce sont la même table. Pour copier une table, écrivez une boucle. [`@std.tablex`] propose `copy`, et `copy(t, {deep = true})` copie aussi les tables qu'elle contient.

## Tables imbriquées

Une table peut contenir d'autres tables. Lisez un champ imbriqué en enchaînant les clés :

```lua
local people = {{name = "Ada", langs = {"Lua", "C"}}}
people[1].langs[2] --> "C"
#people[1].langs --> 2
```

## Dépaqueter une liste

En Lua 5.1, la fonction s'appelle `unpack`, et non `table.unpack`. Elle renvoie les valeurs d'une liste comme plusieurs résultats :

```lua
unpack({ "a", "b" }) --> "a", "b"
```

Suite : [Fonctions et fermetures](functions.md).
