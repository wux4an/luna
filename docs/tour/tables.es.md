---
title: Tablas
order: 20
---

# Tablas

Una tabla es la única estructura de datos de Lua. Funciona como lista, registro, diccionario u objeto. Escribes una tabla con llaves, y lees un campo con un punto o con corchetes:

```lua
local ages = {ada = 36, alan = 41}
ages.ada --> 36
ages["alan"] --> 41
ages.grace --> nil
```

Una clave que falta da `nil`. Escribir `nil` en una clave la elimina.

## Listas

Una lista es una tabla con las claves 1, 2, 3 y así sucesivamente. Lua cuenta desde 1. El operador `#` da la longitud de una lista:

```lua
local primes = {2, 3, 5, 7}
primes[1] --> 2
primes[0] --> nil
#primes --> 4
```

Usa `table.insert` para añadir un valor, y `table.remove` para quitarlo. Ambas funciones trabajan al final de la lista cuando no indicas una posición:

```lua
local queue = { "b", "c" }
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
table.concat(queue, ", ") --> "b, c"
```

Para ordenar una lista, pasa a `table.sort` una función que indique cuándo un valor va primero:

```lua
local scores = { 72, 95, 88 }
table.sort(scores, function(a, b) return a > b end)
table.concat(scores, " ") --> "95 88 72"
```

## Bucles sobre una tabla

`ipairs` recorre las claves 1, 2, 3 en orden, y se detiene en el primer `nil`. `pairs` recorre todas las claves, en un orden no fijo. Ordena tú las claves cuando el orden importa:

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

## Las tablas son referencias

Asignar una tabla copia la referencia, no el contenido. Ambos nombres ven la misma tabla:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
a == b --> true
{1, 2} == {1, 2} --> false
```

Dos tablas son iguales solo cuando son la misma tabla. Para copiar una tabla, escribe un bucle. [`@std.tablex`] tiene `copy`, y `copy(t, {deep = true})` copia también las tablas que contiene.

## Tablas anidadas

Una tabla puede contener otras tablas. Lee un campo anidado encadenando las claves:

```lua
local people = {{name = "Ada", langs = {"Lua", "C"}}}
people[1].langs[2] --> "C"
#people[1].langs --> 2
```

## Desempaquetar una lista

En Lua 5.1 la función se llama `unpack`, no `table.unpack`. Devuelve los valores de una lista como varios resultados:

```lua
unpack({ "a", "b" }) --> "a", "b"
```

Siguiente: [Funciones y clausuras](functions.md).
