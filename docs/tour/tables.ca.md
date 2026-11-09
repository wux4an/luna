---
title: Taules
order: 20
---

# Taules

Una taula és l'única estructura de dades de Lua. Fa de llista, de registre, de diccionari o d'objecte. Escriviu una taula amb claus, i llegiu un camp amb un punt o amb claudàtors:

```lua
local ages = {ada = 36, alan = 41}
ages.ada --> 36
ages["alan"] --> 41
ages.grace --> nil
```

Una clau que falta dona `nil`. Escriure `nil` en una clau l'elimina.

## Llistes

Una llista és una taula amb les claus 1, 2, 3 i així successivament. Lua comença a comptar des de 1. L'operador `#` dona la longitud d'una llista:

```lua
local primes = {2, 3, 5, 7}
primes[1] --> 2
primes[0] --> nil
#primes --> 4
```

Useu `table.insert` per afegir un valor, i `table.remove` per treure'n un. Totes dues funcionen al final de la llista quan no doneu cap posició:

```lua
local queue = { "b", "c" }
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
table.concat(queue, ", ") --> "b, c"
```

Per ordenar una llista, passeu a `table.sort` una funció que digui quan un valor va primer:

```lua
local scores = { 72, 95, 88 }
table.sort(scores, function(a, b) return a > b end)
table.concat(scores, " ") --> "95 88 72"
```

## Bucles sobre una taula

`ipairs` visita les claus 1, 2, 3 en ordre, i s'atura al primer `nil`. `pairs` visita totes les claus, en un ordre no fix. Ordeneu les claus vosaltres quan l'ordre importa:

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

## Les taules són referències

Assignar una taula copia la referència, no el contingut. Tots dos noms veuen la mateixa taula:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
a == b --> true
{1, 2} == {1, 2} --> false
```

Dues taules són iguals només quan són la mateixa taula. Per copiar una taula, escriviu un bucle. [`@std.tablex`] té `copy`, i `copy(t, {deep = true})` també copia les taules que hi ha dins.

## Taules imbricades

Una taula pot contenir altres taules. Llegiu un camp imbricat encadenant les claus:

```lua
local people = {{name = "Ada", langs = {"Lua", "C"}}}
people[1].langs[2] --> "C"
#people[1].langs --> 2
```

## Desempaquetar una llista

A Lua 5.1 la funció es diu `unpack`, no `table.unpack`. Retorna els valors d'una llista com a diversos resultats:

```lua
unpack({ "a", "b" }) --> "a", "b"
```

Següent: [Funcions i clausures](functions.md).
