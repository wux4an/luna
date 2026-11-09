---
title: Tabelle
order: 20
---

# Tabelle

Una tabella è l'unica struttura dati di Lua. Funziona come lista, record, dizionario od oggetto. Si scrive una tabella con le parentesi graffe, e si legge un campo con il punto o con le parentesi quadre:

```lua
local ages = {ada = 36, alan = 41}
ages.ada --> 36
ages["alan"] --> 41
ages.grace --> nil
```

Una chiave mancante dà `nil`. Scrivere `nil` in una chiave la rimuove.

## Liste

Una lista è una tabella con le chiavi 1, 2, 3 e così via. Lua conta da 1. L'operatore `#` dà la lunghezza di una lista:

```lua
local primes = {2, 3, 5, 7}
primes[1] --> 2
primes[0] --> nil
#primes --> 4
```

Usa `table.insert` per aggiungere un valore, e `table.remove` per toglierne uno. Funzionano entrambe alla fine della lista quando non indichi una posizione:

```lua
local queue = { "b", "c" }
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
table.concat(queue, ", ") --> "b, c"
```

Per ordinare una lista, passa a `table.sort` una funzione che dice quando un valore viene prima:

```lua
local scores = { 72, 95, 88 }
table.sort(scores, function(a, b) return a > b end)
table.concat(scores, " ") --> "95 88 72"
```

## Cicli su una tabella

`ipairs` visita le chiavi 1, 2, 3 in ordine, e si ferma al primo `nil`. `pairs` visita ogni chiave, in un ordine non fisso. Ordina tu le chiavi quando l'ordine conta:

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

## Le tabelle sono riferimenti

Assegnare una tabella copia il riferimento, non il contenuto. Entrambi i nomi vedono la stessa tabella:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
a == b --> true
{1, 2} == {1, 2} --> false
```

Due tabelle sono uguali solo quando sono la stessa tabella. Per copiare una tabella, scrivi un ciclo. [`@std.tablex`] ha `copy`, e `copy(t, {deep = true})` copia anche le tabelle interne.

## Tabelle annidate

Una tabella può contenere altre tabelle. Leggi un campo annidato concatenando le chiavi:

```lua
local people = {{name = "Ada", langs = {"Lua", "C"}}}
people[1].langs[2] --> "C"
#people[1].langs --> 2
```

## Scomporre una lista

In Lua 5.1 la funzione si chiama `unpack`, non `table.unpack`. Restituisce i valori di una lista come più risultati:

```lua
unpack({ "a", "b" }) --> "a", "b"
```

Avanti: [Funzioni e closure](functions.md).
