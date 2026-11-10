---
title: Tablas
order: 30
---

# Tablas

Al terminar esta página sabrás construir tablas como listas y registros, recorrerlas y usar las funciones de `table`. La tabla es la única estructura de datos de Lua: las listas, los registros, los conjuntos y los módulos son todos tablas.

## Constructores

Los elementos sin clave forman la parte de lista y reciben las claves 1, 2, 3. `name = value` asigna un campo de registro. `[expression] = value` asigna cualquier clave. Separa los elementos con `,` o `;`; se permite un separador después del último elemento:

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

## Leer, escribir y eliminar

`t.name` es lo mismo que `t["name"]`. Una clave que no existe da `nil`, y asignar `nil` elimina la clave:

```lua
local ages = {ada = 36, alan = 41}
ages.grace = 45
ages.alan = nil
ages.grace --> 45
ages.alan --> nil
ages.who --> nil
```

## Claves

Una clave puede ser cualquier valor excepto `nil` y `NaN`, que lanzan un error. Los números son claves por su valor, así que `1` y `1.0` son la misma clave, pero `"1"` es otra:

```lua
local t = {}
t[1] = "number"
t["1"] = "string"
t[1.0] --> "number"
rawset(t, nil, 1) --> error: table index is nil
```

## Las tablas son referencias

La asignación y el paso de argumentos copian la referencia, no la tabla. Dos tablas son iguales solo cuando son la misma tabla:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
{1, 2} == {1, 2} --> false
```

Para copiar una tabla, copia sus campos en un bucle. La copia es superficial: las tablas anidadas siguen compartidas. [`@std.tablex`](../std/data.md) tiene `copy` con una opción profunda.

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

## Listas y el operador de longitud

Lua cuenta desde 1. `#` da la longitud de una lista:

```lua
local primes = {2, 3, 5, 7}
primes[0] --> nil
primes[#primes + 1] = 11
#primes --> 5
```

`#` solo está definido para una lista sin huecos (sin `nil` entre el primer y el último elemento). Con un hueco, puede devolver cualquier borde. Guarda el conteo en un campo propio, guarda `false` donde falte un valor o usa `table.maxn(t)`, que recorre toda la tabla:

```lua
local sparse = {}
sparse[1] = "a"
sparse[5] = "e"
table.maxn(sparse) --> 5
```

## Recorrer con ipairs, pairs y next

`ipairs` visita 1, 2, 3 en orden y se detiene en el primer `nil`. `pairs` visita cada clave sin un orden fijo, así que ordena las claves cuando el orden importe. Durante un bucle con `pairs` puedes cambiar o eliminar campos, pero añadir una clave no está definido:

```lua
local ages = {ada = 36, alan = 41, grace = 45}
local names = {}
for name in pairs(ages) do names[#names + 1] = name end
table.sort(names)
table.concat(names, ", ") --> "ada, alan, grace"
```

`next(t)` devuelve la primera clave y su valor, o `nil` para una tabla vacía:

```lua
next({}) == nil --> true
next({ada = 36}) --> "ada", 36
```

## Insertar, quitar y unir

`table.insert(t, v)` añade al final, y `table.insert(t, pos, v)` desplaza los elementos siguientes hacia arriba. `table.remove(t)` quita el último elemento, y `table.remove(t, pos)` desplaza los elementos siguientes hacia abajo. `table.concat(t, sep)` une cadenas y números:

```lua
local queue = {"b", "c"}
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
```

## Ordenar

`table.sort` ordena en su sitio con `<`, o con una función que indica cuándo `a` va antes que `b`. La ordenación no es estable, y la función debe dar un orden estricto (`<`, no `<=`):

```lua
local users = {{name = "grace", age = 45}, {name = "ada", age = 36}}
table.sort(users, function(a, b) return a.age < b.age end)
users[1].name --> "ada"
```

## Desempaquetar

En Lua 5.1 la función es la global `unpack`, no `table.unpack`. Los argumentos opcionales dan la primera y la última posición:

```lua
unpack({"a", "b", "c"}) --> "a", "b", "c"
unpack({"a", "b", "c"}, 2, 3) --> "b", "c"
```

Siguiente: [Funciones](functions.md).
