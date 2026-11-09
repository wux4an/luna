---
title: Capcanele Lua 5.1
order: 90
---

# Capcanele Lua 5.1

Acestea sunt diferențele față de alte limbaje, și față de versiunile mai noi de Lua, care costă cel mai mult timp. Fiecare are un exemplu. Cele mai multe vin din Lua 5.1 în sine, nu din luna.

## Listele încep de la 1

Primul element al unei liste este la indexul 1. Indexul 0 este o cheie obișnuită care nu ține nimic:

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## Lungimea unui tabel cu găuri

`#` numără o listă. După ce setezi ultimul element la `nil`, lungimea scade:

```lua
local t = {1, 2, 3}
t[3] = nil
#t --> 2
```

Lua nu definește lungimea unui tabel cu un `nil` la mijloc. Rezultatul poate fi orice margine a tabelului: o poziție care ține o valoare și e urmată de `nil`. Ține listele fără găuri, sau păstrează numărul într-un câmp al tău.

## Fiecare număr este un double

Toate numerele sunt valori în virgulă mobilă pe 64 de biți. Numerele întregi peste 2^53 pierd ultimele cifre, iar `print` arată 14 cifre:

```lua
2^53 + 1 == 2^53 --> true
tostring(2^53) --> "9.007199254741e+15"
```

Când ai nevoie de numere întregi exacte, folosește [`@std.int64`].

## Operatorii pe biți și împărțirea întreagă nu există

Lua 5.1 nu are operatorii `&`, `|`, `~`, `<<` sau `>>`, și nici `//`. Folosește funcțiile din [`@std.bit`] pentru biți, și `math.floor(a / b)` pentru împărțirea întreagă. Acest program folosește `&`:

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

## goto și continue

Lua 5.1 nu are instrucțiunea `goto` și nu are `continue`. `goto` este un nume obișnuit, deci `local goto = 1` este legal. Folosește un `if` în jurul restului corpului buclei, cum arată [Controlul fluxului și bucle](control.md).

## Comparații între numere și șiruri

`==` între un număr și un șir este întotdeauna `false`. Operatorii de ordine `<` și `<=` ridică o eroare pentru perechea aceasta:

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
```

Convertește întâi o parte cu `tonumber` sau `tostring`.

## Tiparele nu sunt expresii regulate

Tiparele lui `string.find`, `match` și `gsub` au clase precum `%d` și `%a`. Nu au alternare, deci `|` este un caracter obișnuit:

```lua
string.find("dog", "cat|dog") --> nil
("a1b22"):match("%d+") --> "1"
```

Pentru expresii regulate, folosește [`@std.regex`], care este PCRE2.

## string.rep nu primește separator

Al doilea argument al lui `string.rep` este numărul de repetări. Un separator este ignorat în tăcere. Construiește textul unit cu `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({ "ab", "ab", "ab" }, "-") --> "ab-ab-ab"
```

## Funcții care nu există

Unele funcții din versiunile mai noi de Lua lipsesc aici, iar unele au alte nume:

| Lua mai nou | În Lua 5.1 | Folosește în schimb |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | niciuna | `{...}` cu `select("#", ...)` |
| biblioteca `utf8` | niciuna | [`@std.utf8`] |
| `coroutine.close` | niciuna | niciuna: o corutină se termină când se termină funcția ei |

## Metametoda length funcționează doar pentru userdata

Lua 5.1 ignoră `__len` pe un tabel. Operatorul `#` numără în continuare partea de listă a tabelului:

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

## Directiva %d taie fracția

`%d` formatează un număr întreg. O fracție este tăiată fără eroare:

```lua
string.format("%d", 3.5) --> "3"
```

Folosește `%.2f` sau `%g` când vrei fracția.

Urmează: [Proiecte](../projects/index.md), unde construiești programe reale.
