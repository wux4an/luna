---
title: Tabelle
order: 30
---

# Tabelle

Alla fine di questa pagina sai costruire tabelle come array e record, scorrerle e usare le funzioni di `table`. La tabella è l'unica struttura dati di Lua: array, record, insiemi e moduli sono tutti tabelle.

## Costruttori

Gli elementi senza chiave formano la parte array e ricevono le chiavi 1, 2, 3. `name = value` imposta un campo di un record. `[expression] = value` imposta una chiave qualsiasi. Separa gli elementi con `,` o `;`; un separatore dopo l'ultimo elemento è permesso:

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

## Lettura, scrittura e rimozione

`t.name` equivale a `t["name"]`. Una chiave mancante dà `nil`, e assegnare `nil` rimuove la chiave:

```lua
local ages = {ada = 36, alan = 41}
ages.grace = 45
ages.alan = nil
ages.grace --> 45
ages.alan --> nil
ages.who --> nil
```

## Chiavi

Una chiave può essere qualsiasi valore tranne `nil` e `NaN`, che sollevano un errore. I numeri sono chiavi per valore, quindi `1` e `1.0` sono la stessa chiave, ma `"1"` è un'altra chiave:

```lua
local t = {}
t[1] = "number"
t["1"] = "string"
t[1.0] --> "number"
rawset(t, nil, 1) --> error: table index is nil
```

## Le tabelle sono riferimenti

L'assegnamento e il passaggio degli argomenti copiano il riferimento, non la tabella. Due tabelle sono uguali solo quando sono la stessa tabella:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
{1, 2} == {1, 2} --> false
```

Per copiare una tabella, copia i suoi campi con un ciclo. La copia è superficiale: le tabelle annidate restano condivise. [`@std.tablex`](../std/data.md) ha `copy` con un'opzione per la copia profonda.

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

## Array e operatore di lunghezza

Lua conta a partire da 1. `#` dà la lunghezza di un array:

```lua
local primes = {2, 3, 5, 7}
primes[0] --> nil
primes[#primes + 1] = 11
#primes --> 5
```

`#` è definito solo per un array senza buchi (nessun `nil` tra il primo e l'ultimo elemento). Con un buco, può restituire un qualsiasi bordo. Conserva il conteggio in un campo tuo, memorizza `false` dove manca un valore, oppure usa `table.maxn(t)`, che scorre tutta la tabella:

```lua
local sparse = {}
sparse[1] = "a"
sparse[5] = "e"
table.maxn(sparse) --> 5
```

## Ciclare con ipairs, pairs e next

`ipairs` visita 1, 2, 3 in ordine e si ferma al primo `nil`. `pairs` visita ogni chiave in un ordine non fisso, quindi ordina le chiavi quando l'ordine conta. Durante un ciclo `pairs` puoi cambiare o rimuovere campi, ma aggiungere una chiave non è definito:

```lua
local ages = {ada = 36, alan = 41, grace = 45}
local names = {}
for name in pairs(ages) do names[#names + 1] = name end
table.sort(names)
table.concat(names, ", ") --> "ada, alan, grace"
```

`next(t)` restituisce la prima chiave e il primo valore, oppure `nil` per una tabella vuota:

```lua
next({}) == nil --> true
next({ada = 36}) --> "ada", 36
```

## Inserire, rimuovere, unire

`table.insert(t, v)` aggiunge in fondo, e `table.insert(t, pos, v)` sposta in avanti gli elementi successivi. `table.remove(t)` rimuove l'ultimo elemento, e `table.remove(t, pos)` sposta indietro gli elementi successivi. `table.concat(t, sep)` unisce stringhe e numeri:

```lua
local queue = {"b", "c"}
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
```

## Ordinamento

`table.sort` ordina sul posto con `<`, oppure con una funzione che dice quando `a` viene prima di `b`. L'ordinamento non è stabile, e la funzione deve essere un ordine stretto (`<`, non `<=`):

```lua
local users = {{name = "grace", age = 45}, {name = "ada", age = 36}}
table.sort(users, function(a, b) return a.age < b.age end)
users[1].name --> "ada"
```

## Spacchettamento

In Lua 5.1 la funzione è la globale `unpack`, non `table.unpack`. Gli argomenti facoltativi indicano la prima e l'ultima posizione:

```lua
unpack({"a", "b", "c"}) --> "a", "b", "c"
unpack({"a", "b", "c"}, 2, 3) --> "b", "c"
```

Avanti: [Funzioni](functions.md).
