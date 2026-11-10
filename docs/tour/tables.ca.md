---
title: Taules
order: 30
---

# Taules

Al final d'aquesta pàgina sabràs construir taules com a llistes i com a registres, recórrer-les i usar les funcions de `table`. La taula és l'única estructura de dades de Lua: les llistes, els registres, els conjunts i els mòduls són tots taules.

## Constructors

Els elements sense clau formen la part de llista i reben les claus 1, 2, 3. `name = value` assigna un camp de registre. `[expression] = value` assigna qualsevol clau. Separa els elements amb `,` o `;`; també es permet un separador després de l'últim element:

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

## Llegir, escriure i eliminar

`t.name` és el mateix que `t["name"]`. Una clau que falta dona `nil`, i assignar `nil` elimina la clau:

```lua
local ages = {ada = 36, alan = 41}
ages.grace = 45
ages.alan = nil
ages.grace --> 45
ages.alan --> nil
ages.who --> nil
```

## Claus

Una clau pot ser qualsevol valor excepte `nil` i `NaN`, que llancen un error. Els nombres són claus pel seu valor, així que `1` i `1.0` són la mateixa clau, però `"1"` és una altra:

```lua
local t = {}
t[1] = "number"
t["1"] = "string"
t[1.0] --> "number"
rawset(t, nil, 1) --> error: table index is nil
```

## Les taules són referències

L'assignació i el pas d'arguments copien la referència, no la taula. Dues taules només són iguals quan són la mateixa taula:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
{1, 2} == {1, 2} --> false
```

Per copiar una taula, copia els camps en un bucle. La còpia és superficial: les taules imbricades continuen compartides. [`@std.tablex`](../std/data.md) té `copy`, amb una opció per fer una còpia profunda.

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

## Llistes i l'operador de longitud

A Lua el recompte comença a 1. `#` dona la longitud d'una llista:

```lua
local primes = {2, 3, 5, 7}
primes[0] --> nil
primes[#primes + 1] = 11
#primes --> 5
```

`#` només està definit per a una llista sense forats (cap `nil` entre el primer i l'últim element). Amb un forat, pot retornar qualsevol frontera. Guarda el recompte en un camp propi, posa `false` on falti un valor, o usa `table.maxn(t)`, que recorre tota la taula:

```lua
local sparse = {}
sparse[1] = "a"
sparse[5] = "e"
table.maxn(sparse) --> 5
```

## Recórrer amb ipairs, pairs i next

`ipairs` visita 1, 2, 3 en ordre i s'atura en el primer `nil`. `pairs` visita totes les claus en un ordre no fix, així que ordena les claus quan l'ordre importi. Durant un bucle `pairs` pots canviar o eliminar camps, però afegir una clau és indefinit:

```lua
local ages = {ada = 36, alan = 41, grace = 45}
local names = {}
for name in pairs(ages) do names[#names + 1] = name end
table.sort(names)
table.concat(names, ", ") --> "ada, alan, grace"
```

`next(t)` retorna la primera clau i el seu valor, o `nil` per a una taula buida:

```lua
next({}) == nil --> true
next({ada = 36}) --> "ada", 36
```

## Inserir, eliminar, unir

`table.insert(t, v)` afegeix al final, i `table.insert(t, pos, v)` desplaça cap amunt els elements posteriors. `table.remove(t)` elimina l'últim element, i `table.remove(t, pos)` desplaça cap avall els elements posteriors. `table.concat(t, sep)` uneix cadenes i nombres:

```lua
local queue = {"b", "c"}
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
```

## Ordenació

`table.sort` ordena al seu lloc amb `<`, o amb una funció que indica quan `a` va abans que `b`. L'ordenació no és estable, i la funció ha de ser un ordre estricte (`<`, no `<=`):

```lua
local users = {{name = "grace", age = 45}, {name = "ada", age = 36}}
table.sort(users, function(a, b) return a.age < b.age end)
users[1].name --> "ada"
```

## Desempaquetar

A Lua 5.1 la funció és la global `unpack`, no `table.unpack`. Els arguments opcionals donen la primera i la darrera posició:

```lua
unpack({"a", "b", "c"}) --> "a", "b", "c"
unpack({"a", "b", "c"}, 2, 3) --> "b", "c"
```

Següent: [Funcions i clausures](functions.md).
