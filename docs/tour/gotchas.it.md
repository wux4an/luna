---
title: Trappole di Lua 5.1
order: 90
---

# Trappole di Lua 5.1

Sono le differenze rispetto ad altri linguaggi, e rispetto alle versioni successive di Lua, che fanno perdere più tempo alle persone. Ognuna ha un esempio. La maggior parte deriva da Lua 5.1 stesso, non da luna.

## Le liste partono da 1

Il primo elemento di una lista si trova all'indice 1. L'indice 0 è una chiave normale che non contiene nulla:

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## La lunghezza di una tabella con buchi

`#` conta una lista. Dopo aver impostato a `nil` l'ultimo elemento, la lunghezza diminuisce:

```lua
local t = {1, 2, 3}
t[3] = nil
#t --> 2
```

Lua non definisce la lunghezza di una tabella con un `nil` in mezzo. Il risultato può essere un qualsiasi confine della tabella: una posizione che contiene un valore ed è seguita da `nil`. Tieni le liste senza buchi, oppure conserva il conteggio in un campo tuo.

## Ogni numero è un double

Tutti i numeri sono valori in virgola mobile a 64 bit. Gli interi sopra 2^53 perdono le ultime cifre, e `print` mostra 14 cifre:

```lua
2^53 + 1 == 2^53 --> true
tostring(2^53) --> "9.007199254741e+15"
```

Quando ti servono interi esatti, usa [`@std.int64`].

## Non esistono operatori bit a bit né divisione intera

Lua 5.1 non ha gli operatori `&`, `|`, `~`, `<<` o `>>`, né `//`. Per i bit usa le funzioni di [`@std.bit`], e per la divisione intera `math.floor(a / b)`. Questo programma usa `&`:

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

## goto e continue

Lua 5.1 non ha l'istruzione `goto` né `continue`. `goto` è un nome normale, quindi `local goto = 1` è valido. Usa un `if` attorno al resto del corpo del ciclo, come mostra [Controllo di flusso e cicli](control.md).

## Confronti tra numeri e stringhe

`==` tra un numero e una stringa è sempre `false`. Gli operatori di ordine `<` e `<=` sollevano un errore per quella coppia:

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
```

Converti prima un lato con `tonumber` o `tostring`.

## I pattern non sono espressioni regolari

I pattern di `string.find`, `match` e `gsub` hanno classi come `%d` e `%a`. Non hanno alternanza, quindi `|` è un carattere normale:

```lua
string.find("dog", "cat|dog") --> nil
("a1b22"):match("%d+") --> "1"
```

Per le espressioni regolari, usa [`@std.regex`], che è PCRE2.

## string.rep non accetta un separatore

Il secondo argomento di `string.rep` è il conteggio. Un separatore viene ignorato in silenzio. Costruisci il testo unito con `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({ "ab", "ab", "ab" }, "-") --> "ab-ab-ab"
```

## Funzioni che non esistono

Alcune funzioni delle versioni successive di Lua mancano qui, e altre hanno nomi diversi:

| Lua successivo | In Lua 5.1 | Da usare al suo posto |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | nessuna | `{...}` con `select("#", ...)` |
| libreria `utf8` | nessuna | [`@std.utf8`] |
| `coroutine.close` | nessuna | nessuna: una coroutine termina quando la sua funzione ritorna |

## La metafunzione di lunghezza funziona solo per i userdata

Lua 5.1 ignora `__len` su una tabella. L'operatore `#` conta comunque la parte lista della tabella:

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

## La direttiva %d tronca la parte frazionaria

`%d` formatta un intero. La parte frazionaria viene tagliata senza errori:

```lua
string.format("%d", 3.5) --> "3"
```

Usa `%.2f` o `%g` quando vuoi la parte frazionaria.

Avanti: [Progetti](../projects/index.md), dove costruisci programmi reali.
