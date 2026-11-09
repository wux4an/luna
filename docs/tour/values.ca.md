---
title: Valors i cadenes
order: 10
---

# Valors i cadenes

Lua té vuit tipus de valor. Useu sobretot sis d'ells:

| Tipus | Exemples |
|---|---|
| `nil` | el valor d'una variable o d'un camp que no conté res |
| `boolean` | `true`, `false` |
| `number` | `42`, `3.5`, `1e6`, `0xff` |
| `string` | `"text"`, `'text'`, `[[text]]` |
| `table` | `{1, 2, 3}`, `{name = "Ada"}` |
| `function` | `print`, `function(x) return x end` |

La funció `type` indica quin tipus té un valor:

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
```

## Nombres

Lua 5.1 té un sol tipus de nombre. Cada nombre és un valor de coma flotant de 64 bits, així que els enters només són exactes fins a 2^53. La pàgina [Trampes de Lua 5.1](gotchas.md) explica què vol dir això, i [`@std.int64`] dona enters exactes.

```lua
42 / 8 --> 5.25
7 % 3 --> 1
2 ^ 10 --> 1024
1 / 3 .. "" --> "0.33333333333333"
```

## Cadenes

Una cadena és una seqüència de bytes. Les cadenes no canvien: cada operació retorna una cadena diferent. Uniu cadenes amb `..`:

```lua
"Lua " .. "5.1" --> "Lua 5.1"
"Lua " .. 5.1 --> "Lua 5.1"
("lua"):upper() --> "LUA"
("%s has %d items"):format("cart", 3) --> "cart has 3 items"
```

L'operador `#` compta bytes, no caràcters. La lletra `é` ocupa dos bytes en UTF-8, així que `#"héllo"` és 6. Useu [`@std.utf8`] per comptar caràcters.

```lua
#"Lua" --> 3
#"héllo" --> 6
```

Una cadena llarga entre claudàtors dobles no té seqüències d'escapament. La barra invertida continua sent una barra invertida:

```lua
[[C:\temp]] --> "C:\\temp"
```

Per formatar nombres i text, useu `string.format`, o el mètode `:format` d'una cadena:

```lua
string.format("%5.2f", 3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
```

## Conversions

Lua converteix una cadena en nombre en les operacions aritmètiques, i un nombre en cadena amb `..`. Les altres conversions són explícites:

```lua
"10" + 5 --> 15
10 .. "" --> "10"
tostring(12.0) --> "12"
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
```

`tonumber` retorna `nil` quan el text no és un nombre.

## Cert i fals

Només `nil` i `false` són falsos. El zero i la cadena buida són certs. L'operador `or` retorna el seu primer valor cert, així que dona un valor per defecte:

```lua
(0 and "zero is true") --> "zero is true"
(nil or "default") --> "default"
```

## Comparacions

`==` compara valors del mateix tipus. Una cadena i un nombre mai són iguals, encara que s'assemblin:

```lua
"10" == 10 --> false
"abc" < "abd" --> true
```

Següent: [Taules](tables.md).
