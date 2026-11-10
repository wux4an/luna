---
title: Valori și tipuri
order: 10
---

# Valori și tipuri

Până la finalul paginii știi tipurile din Lua 5.1, ce înseamnă o valoare adevărată, cum se comportă numerele și cum funcționează șirurile.

## Cele opt tipuri

`type` returnează numele tipului unei valori. O variabilă nu are tip: valoarea ei îl are.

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

Un `thread` este o corutină, iar `userdata` este o valoare făcută de cod C, cum ar fi un fișier deschis.

## Nil și booleni

`nil` este valoarea a ceva care nu există: o variabilă nesetată, un câmp lipsă sau un argument lipsă. Doar `nil` și `false` sunt false. Orice altă valoare este adevărată, inclusiv `0` și șirul gol:

```lua
local config = {port = 8080}
config.host --> nil
(0 and "zero is true") --> "zero is true"
(("") and "empty is true") --> "empty is true"
```

## Numere

Lua 5.1 are un singur tip de număr: un număr în virgulă mobilă de 64 de biți. Nu există numere întregi. Numerele întregi sunt exacte până la 2^53. Scrie numerele în zecimal, cu exponent sau în hexazecimal:

```lua
3 == 3.0 --> true
2^53 + 1 == 2^53 --> true
1e3 --> 1000
0xff --> 255
```

Împărțirea la zero nu ridică o eroare. Dă infinit sau `NaN` („not a number”) pentru `0/0`. `NaN` este singura valoare care nu este egală cu ea însăși:

```lua
1 / 0 --> math.huge
0 / 0 ~= 0 / 0 --> true
```

## Șiruri

Un șir este o succesiune de octeți, care nu se poate modifica. Nicio operație nu schimbă un șir: fiecare returnează un alt șir. `#` numără octeții, nu caracterele:

```lua
#"Lua" --> 3
#"héllo" --> 6
```

Litera `é` ocupă doi octeți în UTF-8. Folosește [`@std.utf8`](../std/text.md) ca să numeri caractere.

Scrie un șir între ghilimele simple sau duble. Secvențele de escape încep cu backslash. `\65` este un octet dat în zecimal; Lua 5.1 nu are `\x41` și nu are `\u{...}`:

```lua
"tab:\tend" --> "tab:\tend"
'it\'s' --> "it's"
"\65\66\67" --> "ABC"
```

Un șir între paranteze lungi nu are secvențe de escape și poate ocupa mai multe linii. Lua elimină un rând nou care urmează imediat după paranteza de deschidere. Adaugă semne `=` când textul conține `]]`:

```lua
[[C:\temp]] --> "C:\\temp"
[==[a]]b]==] --> "a]]b"
local poem = [[
first
second]]
poem --> "first\nsecond"
```

## Concatenare și conversii

`..` unește șiruri. Lua convertește un șir în număr în aritmetică, și un număr în șir în `..`. Comparațiile nu convertesc niciodată:

```lua
"Lua " .. 5.1 --> "Lua 5.1"
"10" + 5 --> 15
10 .. 20 --> "1020"
"10" == 10 --> false
```

`tostring` și `tonumber` convertesc intenționat. `tonumber` returnează `nil` când textul nu este un număr. Al doilea argument este baza, de la 2 la 36:

```lua
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
tonumber("ff", 16) --> 255
tostring(12.5) --> "12.5"
```

## Cum se afișează numerele

`tostring` folosește 14 cifre semnificative și scrie numerele întregi fără punct zecimal:

```lua
tostring(10 / 2) --> "5"
tostring(0.1 + 0.2) --> "0.3"
tostring(1e15) --> "1e+15"
```

Urmează: [Variabile, domeniu și operatori](variables.md).
