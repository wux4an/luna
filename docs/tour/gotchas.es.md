---
title: Trampas de Lua 5.1
order: 90
---

# Trampas de Lua 5.1

Estas son las diferencias con otros lenguajes, y con versiones posteriores de Lua, que más tiempo le cuestan a la gente. Cada una tiene un ejemplo. La mayoría viene de Lua 5.1 en sí, no de luna.

## Las listas empiezan en 1

El primer elemento de una lista está en el índice 1. El índice 0 es una clave común que no contiene nada:

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## La longitud de una tabla con huecos

`#` cuenta una lista. Después de poner `nil` en el último elemento, la longitud disminuye:

```lua
local t = {1, 2, 3}
t[3] = nil
#t --> 2
```

Lua no define la longitud de una tabla con un `nil` en medio. El resultado puede ser cualquier borde de la tabla: una posición que contiene un valor y va seguida de `nil`. Mantén las listas sin huecos, o guarda el conteo en un campo propio.

## Todos los números son dobles

Todos los números son valores de punto flotante de 64 bits. Los enteros por encima de 2^53 pierden sus últimos dígitos, y `print` muestra 14 dígitos:

```lua
2^53 + 1 == 2^53 --> true
tostring(2^53) --> "9.007199254741e+15"
```

Cuando necesites enteros exactos, usa [`@std.int64`].

## Los operadores de bits y la división entera no existen

Lua 5.1 no tiene los operadores `&`, `|`, `~`, `<<` ni `>>`, ni `//`. Usa las funciones de [`@std.bit`] para los bits, y `math.floor(a / b)` para la división entera. Este programa usa `&`:

```sh
echo 'print(5 & 3)' > bits.lua
luna run bits.lua
```

```text
error[E0102]: ')' expected near '&'
  --> bits.lua:1:9
   |
 1 | print(5 & 3)
   |         ^
   |
   = note: `luna --explain E0102`
```

## goto y continue

Lua 5.1 no tiene la sentencia `goto` ni `continue`. `goto` es un nombre común, así que `local goto = 1` es válido. Usa un `if` alrededor del resto del cuerpo del bucle, como muestra [Control de flujo y bucles](control.md).

## Comparaciones entre números y cadenas

`==` entre un número y una cadena es siempre `false`. Los operadores de orden `<` y `<=` lanzan un error para esa pareja:

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
```

Convierte primero uno de los lados con `tonumber` o `tostring`.

## Los patrones no son expresiones regulares

Los patrones de `string.find`, `match` y `gsub` tienen clases como `%d` y `%a`. No tienen alternancia, así que `|` es un carácter común:

```lua
string.find("dog", "cat|dog") --> nil
("a1b22"):match("%d+") --> "1"
```

Para expresiones regulares, usa [`@std.regex`], que es PCRE2.

## string.rep no admite separador

El segundo argumento de `string.rep` es el número de repeticiones. Un separador se ignora sin avisar. Construye el texto unido con `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({ "ab", "ab", "ab" }, "-") --> "ab-ab-ab"
```

## Funciones que no existen

Algunas funciones de versiones posteriores de Lua faltan aquí, y algunas tienen otro nombre:

| Lua posterior | En Lua 5.1 | Usa en su lugar |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | ninguna | `{...}` con `select("#", ...)` |
| biblioteca `utf8` | ninguna | [`@std.utf8`] |
| `coroutine.close` | ninguna | ninguna: una corrutina termina cuando su función retorna |

## El metamétodo de longitud solo funciona con userdata

Lua 5.1 ignora `__len` en una tabla. El operador `#` sigue contando la parte de lista de la tabla:

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

## La directiva %d corta la parte decimal

`%d` da formato a un entero. La parte decimal se corta sin error:

```lua
string.format("%d", 3.5) --> "3"
```

Usa `%.2f` o `%g` cuando quieras la parte decimal.

Siguiente: [Proyectos](../projects/index.md), donde construyes programas reales.
