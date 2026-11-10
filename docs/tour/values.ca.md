---
title: Valors i tipus
order: 10
---

# Valors i tipus

Al final d'aquesta pàgina coneixeràs els tipus de Lua 5.1, què es considera cert, com es comporten els nombres i com funcionen les cadenes.

## Els vuit tipus

`type` retorna el nom del tipus d'un valor. Una variable no té tipus: el seu valor sí.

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

Un `thread` és una corrutina, i `userdata` és un valor fet per codi C, com un fitxer obert.

## Nil i booleans

`nil` és el valor d'una cosa que no hi és: una variable sense assignar, un camp que falta o un argument que no s'ha passat. Només `nil` i `false` compten com a fals. Qualsevol altre valor és cert, inclosos `0` i la cadena buida:

```lua
local config = {port = 8080}
config.host --> nil
(0 and "zero is true") --> "zero is true"
(("") and "empty is true") --> "empty is true"
```

## Nombres

Lua 5.1 té un sol tipus de nombre: un nombre de coma flotant de 64 bits. No hi ha enters. Els nombres enters són exactes fins a 2^53. Escriu els nombres en decimal, amb exponent, o en hexadecimal:

```lua
3 == 3.0 --> true
2^53 + 1 == 2^53 --> true
1e3 --> 1000
0xff --> 255
```

Dividir per zero no llança cap error. Dona infinit, o `NaN` ("not a number") per a `0/0`. `NaN` és l'únic valor que no és igual a si mateix:

```lua
1 / 0 --> math.huge
0 / 0 ~= 0 / 0 --> true
```

## Cadenes

Una cadena és una seqüència immutable de bytes. Cap operació no canvia una cadena: cadascuna en retorna una de diferent. `#` compta bytes, no caràcters:

```lua
#"Lua" --> 3
#"héllo" --> 6
```

La lletra `é` ocupa dos bytes en UTF-8. Usa [`@std.utf8`](../std/text.md) per comptar caràcters.

Escriu una cadena amb cometes simples o dobles. Les seqüències d'escapament comencen amb una barra invertida. `\65` és un valor de byte decimal; Lua 5.1 no té `\x41` ni `\u{...}`:

```lua
"tab:\tend" --> "tab:\tend"
'it\'s' --> "it's"
"\65\66\67" --> "ABC"
```

Una cadena entre claudàtors llargs no té seqüències d'escapament i pot ocupar diverses línies. Lua descarta un salt de línia just després del claudàtor d'obertura. Afegeix signes `=` quan el text contingui `]]`:

```lua
[[C:\temp]] --> "C:\\temp"
[==[a]]b]==] --> "a]]b"
local poem = [[
first
second]]
poem --> "first\nsecond"
```

## Unir i convertir

`..` uneix cadenes. Lua converteix una cadena en nombre en les operacions aritmètiques, i un nombre en cadena dins de `..`. Les comparacions mai no converteixen:

```lua
"Lua " .. 5.1 --> "Lua 5.1"
"10" + 5 --> 15
10 .. 20 --> "1020"
"10" == 10 --> false
```

`tostring` i `tonumber` converteixen de manera explícita. `tonumber` retorna `nil` quan el text no és un nombre. El segon argument és la base, de 2 a 36:

```lua
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
tonumber("ff", 16) --> 255
tostring(12.5) --> "12.5"
```

## Com s'imprimeixen els nombres

`tostring` usa 14 xifres significatives i escriu els nombres enters sense punt decimal:

```lua
tostring(10 / 2) --> "5"
tostring(0.1 + 0.2) --> "0.3"
tostring(1e15) --> "1e+15"
```

Següent: [Variables, àmbit i operadors](variables.md).
