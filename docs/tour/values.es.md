---
title: Valores y cadenas
order: 10
---

# Valores y cadenas

Lua tiene ocho tipos de valor. Usas seis de ellos con más frecuencia:

| Tipo | Ejemplos |
|---|---|
| `nil` | el valor de una variable o campo que no contiene nada |
| `boolean` | `true`, `false` |
| `number` | `42`, `3.5`, `1e6`, `0xff` |
| `string` | `"text"`, `'text'`, `[[text]]` |
| `table` | `{1, 2, 3}`, `{name = "Ada"}` |
| `function` | `print`, `function(x) return x end` |

La función `type` indica qué tipo tiene un valor:

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
```

## Números

Lua 5.1 tiene un solo tipo de número. Cada número es un valor de punto flotante de 64 bits, así que los enteros son exactos solo hasta 2^53. La página [Trampas de Lua 5.1](gotchas.md) explica lo que eso significa, y [`@std.int64`] da enteros exactos.

```lua
42 / 8 --> 5.25
7 % 3 --> 1
2 ^ 10 --> 1024
1 / 3 .. "" --> "0.33333333333333"
```

## Cadenas

Una cadena es una secuencia de bytes. Las cadenas no cambian: cada operación devuelve una cadena distinta. Une cadenas con `..`:

```lua
"Lua " .. "5.1" --> "Lua 5.1"
"Lua " .. 5.1 --> "Lua 5.1"
("lua"):upper() --> "LUA"
("%s has %d items"):format("cart", 3) --> "cart has 3 items"
```

El operador `#` cuenta bytes, no caracteres. La letra `é` ocupa dos bytes en UTF-8, así que `#"héllo"` es 6. Usa [`@std.utf8`] para contar caracteres.

```lua
#"Lua" --> 3
#"héllo" --> 6
```

Una cadena larga entre dobles corchetes no tiene secuencias de escape. La barra invertida sigue siendo una barra invertida:

```lua
[[C:\temp]] --> "C:\\temp"
```

Para dar formato a números y texto, usa `string.format`, o el método `:format` de una cadena:

```lua
string.format("%5.2f", 3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
```

## Conversiones

Lua convierte una cadena en número en las operaciones aritméticas, y un número en cadena con `..`. Las demás conversiones son explícitas:

```lua
"10" + 5 --> 15
10 .. "" --> "10"
tostring(12.0) --> "12"
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
```

`tonumber` devuelve `nil` cuando el texto no es un número.

## Verdadero y falso

Solo `nil` y `false` son falsos. El cero y la cadena vacía son verdaderos. El operador `or` devuelve su primer valor verdadero, así que sirve para dar un valor por defecto:

```lua
(0 and "zero is true") --> "zero is true"
(nil or "default") --> "default"
```

## Comparaciones

`==` compara valores del mismo tipo. Una cadena y un número nunca son iguales, aunque parezcan iguales:

```lua
"10" == 10 --> false
"abc" < "abd" --> true
```

Siguiente: [Tablas](tables.md).
