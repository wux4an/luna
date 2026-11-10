---
title: Valores y tipos
order: 10
---

# Valores y tipos

Al terminar esta página conocerás los tipos de Lua 5.1, qué cuenta como verdadero, cómo se comportan los números y cómo funcionan las cadenas.

## Los ocho tipos

`type` devuelve el nombre del tipo de un valor. Una variable no tiene tipo: su valor sí.

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
type(coroutine.create(function() end)) --> "thread"
type(io.stdout) --> "userdata"
```

Un `thread` es una corrutina, y `userdata` es un valor creado por código C, como un archivo abierto.

## Nil y booleanos

`nil` es el valor de algo que no está: una variable sin asignar, un campo que falta o un argumento que no se pasó. Solo `nil` y `false` cuentan como falso. Todos los demás valores son verdaderos, incluidos `0` y la cadena vacía:

```lua
local config = {port = 8080}
config.host --> nil
(0 and "zero is true") --> "zero is true"
(("") and "empty is true") --> "empty is true"
```

## Números

Lua 5.1 tiene un solo tipo de número: un número de punto flotante de 64 bits. No hay enteros. Los números enteros son exactos hasta 2^53. Escribe los números en decimal, con exponente o en hexadecimal:

```lua
3 == 3.0 --> true
2^53 + 1 == 2^53 --> true
1e3 --> 1000
0xff --> 255
```

Dividir entre cero no lanza un error. Da infinito, o `NaN` («no es un número») para `0/0`. `NaN` es el único valor que no es igual a sí mismo:

```lua
1 / 0 --> math.huge
0 / 0 ~= 0 / 0 --> true
```

## Cadenas

Una cadena es una secuencia inmutable de bytes. Ninguna operación cambia una cadena: cada una devuelve una cadena distinta. `#` cuenta bytes, no caracteres:

```lua
#"Lua" --> 3
#"héllo" --> 6
```

La letra `é` ocupa dos bytes en UTF-8. Usa [`@std.utf8`](../std/text.md) para contar caracteres.

Escribe una cadena entre comillas simples o dobles. Los escapes empiezan con una barra invertida. `\65` es un byte en decimal; Lua 5.1 no tiene `\x41` ni `\u{...}`:

```lua
"tab:\tend" --> "tab:\tend"
'it\'s' --> "it's"
"\65\66\67" --> "ABC"
```

Una cadena entre corchetes largos no tiene escapes y puede ocupar varias líneas. Lua descarta el salto de línea justo después del corchete de apertura. Añade signos `=` cuando el texto contenga `]]`:

```lua
[[C:\temp]] --> "C:\\temp"
[==[a]]b]==] --> "a]]b"
local poem = [[
first
second]]
poem --> "first\nsecond"
```

## Unir y convertir

`..` une cadenas. Lua convierte una cadena en número en las operaciones aritméticas, y un número en cadena con `..`. Las comparaciones nunca convierten:

```lua
"Lua " .. 5.1 --> "Lua 5.1"
"10" + 5 --> 15
10 .. 20 --> "1020"
"10" == 10 --> false
```

`tostring` y `tonumber` convierten a propósito. `tonumber` devuelve `nil` cuando el texto no es un número. Un segundo argumento es la base, de 2 a 36:

```lua
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
tonumber("ff", 16) --> 255
tostring(12.5) --> "12.5"
```

## Cómo se imprimen los números

`tostring` usa 14 cifras significativas y escribe los números enteros sin punto decimal:

```lua
tostring(10 / 2) --> "5"
tostring(0.1 + 0.2) --> "0.3"
tostring(1e15) --> "1e+15"
```

Siguiente: [Variables, ámbito y operadores](variables.md).
