---
title: Tabele
order: 20
---

# Tabele

Un tabel este singura structură de date din Lua. Funcționează ca listă, înregistrare, dicționar sau obiect. Scrii un tabel cu acolade, iar citești un câmp cu punct sau cu paranteze pătrate:

```lua
local ages = {ada = 36, alan = 41}
ages.ada --> 36
ages["alan"] --> 41
ages.grace --> nil
```

O cheie care lipsește dă `nil`. Scrierea lui `nil` într-o cheie o șterge.

## Liste

O listă este un tabel cu cheile 1, 2, 3 și așa mai departe. Lua numără de la 1. Operatorul `#` dă lungimea unei liste:

```lua
local primes = {2, 3, 5, 7}
primes[1] --> 2
primes[0] --> nil
#primes --> 4
```

Folosește `table.insert` ca să adaugi o valoare, și `table.remove` ca să scoți una. Ambele lucrează la capătul listei când nu dai o poziție:

```lua
local queue = { "b", "c" }
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
table.concat(queue, ", ") --> "b, c"
```

Ca să sortezi o listă, dă lui `table.sort` o funcție care spune când o valoare vine prima:

```lua
local scores = { 72, 95, 88 }
table.sort(scores, function(a, b) return a > b end)
table.concat(scores, " ") --> "95 88 72"
```

## Bucle peste un tabel

`ipairs` parcurge cheile 1, 2, 3 în ordine, și se oprește la primul `nil`. `pairs` parcurge fiecare cheie, într-o ordine nefixată. Sortează singur cheile când ordinea contează:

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

## Tabelele sunt referințe

Atribuirea unui tabel copiază referința, nu conținutul. Ambele nume văd același tabel:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
a == b --> true
{1, 2} == {1, 2} --> false
```

Două tabele sunt egale doar când sunt același tabel. Ca să copiezi un tabel, scrie o buclă. [`@std.tablex`] are `copy`, iar `copy(t, {deep = true})` copiază și tabelele din interior.

## Tabele imbricate

Un tabel poate ține alte tabele. Citești un câmp imbricat înlănțuind cheile:

```lua
local people = {{name = "Ada", langs = {"Lua", "C"}}}
people[1].langs[2] --> "C"
#people[1].langs --> 2
```

## Despachetarea unei liste

În Lua 5.1 funcția se numește `unpack`, nu `table.unpack`. Întoarce valorile unei liste ca mai multe rezultate:

```lua
unpack({ "a", "b" }) --> "a", "b"
```

Urmează: [Funcții și closure-uri](functions.md).
