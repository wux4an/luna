---
title: Tabele
order: 30
---

# Tabele

Până la finalul paginii creezi tabele ca liste și înregistrări, parcurgi tabelele și folosești funcțiile `table`. Tabelul este singura structură de date din Lua: listele, înregistrările, mulțimile și modulele sunt toate tabele.

## Constructori

Elementele fără cheie formează partea de listă și primesc cheile 1, 2, 3. `name = value` setează un câmp de înregistrare. `[expression] = value` setează orice cheie. Desparte elementele cu `,` sau `;`; un separator după ultimul element este permis:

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

## Citire, scriere și ștergere

`t.name` este același lucru cu `t["name"]`. O cheie lipsă dă `nil`, iar atribuirea lui `nil` șterge cheia:

```lua
local ages = {ada = 36, alan = 41}
ages.grace = 45
ages.alan = nil
ages.grace --> 45
ages.alan --> nil
ages.who --> nil
```

## Chei

O cheie poate fi orice valoare în afară de `nil` și `NaN`, care ridică o eroare. Numerele sunt chei după valoare, deci `1` și `1.0` sunt aceeași cheie, dar `"1"` este alta:

```lua
local t = {}
t[1] = "number"
t["1"] = "string"
t[1.0] --> "number"
rawset(t, nil, 1) --> error: table index is nil
```

## Tabelele sunt referințe

Atribuirea și transmiterea argumentelor copiază referința, nu tabelul. Două tabele sunt egale doar când sunt același tabel:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
{1, 2} == {1, 2} --> false
```

Ca să copiezi un tabel, copiază câmpurile lui într-o buclă. Copia este superficială: tabelele imbricate rămân comune. [`@std.tablex`](../std/data.md) are `copy`, cu o opțiune pentru copiere adâncă.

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

## Liste și operatorul de lungime

Lua numără de la 1. `#` dă lungimea unei liste:

```lua
local primes = {2, 3, 5, 7}
primes[0] --> nil
primes[#primes + 1] = 11
#primes --> 5
```

`#` este definit doar pentru o listă fără găuri (fără `nil` între primul și ultimul element). Cu o gaură, poate returna orice margine. Păstrează numărul într-un câmp al tău, pune `false` acolo unde lipsește o valoare sau folosește `table.maxn(t)`, care parcurge tot tabelul:

```lua
local sparse = {}
sparse[1] = "a"
sparse[5] = "e"
table.maxn(sparse) --> 5
```

## Bucle cu ipairs, pairs și next

`ipairs` parcurge 1, 2, 3 în ordine și se oprește la primul `nil`. `pairs` parcurge fiecare cheie fără o ordine fixă, deci sortează cheile când ordinea contează. În timpul unei bucle `pairs` poți modifica sau șterge câmpuri, dar adăugarea unei chei este nedefinită:

```lua
local ages = {ada = 36, alan = 41, grace = 45}
local names = {}
for name in pairs(ages) do names[#names + 1] = name end
table.sort(names)
table.concat(names, ", ") --> "ada, alan, grace"
```

`next(t)` returnează prima cheie și valoarea ei, sau `nil` pentru un tabel gol:

```lua
next({}) == nil --> true
next({ada = 36}) --> "ada", 36
```

## Inserare, ștergere, unire

`table.insert(t, v)` adaugă la sfârșit, iar `table.insert(t, pos, v)` mută elementele următoare în sus. `table.remove(t)` șterge ultimul element, iar `table.remove(t, pos)` mută elementele următoare în jos. `table.concat(t, sep)` unește șiruri și numere:

```lua
local queue = {"b", "c"}
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
```

## Sortare

`table.sort` sortează pe loc cu `<`, sau cu o funcție care spune când `a` vine înaintea lui `b`. Sortarea nu este stabilă, iar funcția trebuie să fie o ordine strictă (`<`, nu `<=`):

```lua
local users = {{name = "grace", age = 45}, {name = "ada", age = 36}}
table.sort(users, function(a, b) return a.age < b.age end)
users[1].name --> "ada"
```

## Despachetare

În Lua 5.1, funcția este `unpack`, globală, nu `table.unpack`. Argumentele opționale dau prima și ultima poziție:

```lua
unpack({"a", "b", "c"}) --> "a", "b", "c"
unpack({"a", "b", "c"}, 2, 3) --> "b", "c"
```

Urmează: [Funcții](functions.md).
