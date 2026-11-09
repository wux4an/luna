---
title: Errori
order: 50
---

# Errori

`error` ferma il programma con un valore. Il più delle volte il valore è un messaggio. `pcall` esegue una funzione e intercetta un errore, così il programma va avanti:

```lua
local ok, err = pcall(error, "disk full", 0)
ok --> false
err --> "disk full"
```

Il secondo argomento di `error` indica a che cosa punta il messaggio. `0` non aggiunge alcuna posizione, come sopra. `1`, il predefinito, aggiunge il file e la riga da cui è stato chiamato `error`. `2` indica il chiamante. Il valore può essere un qualsiasi valore Lua, non solo una stringa:

```lua
local ok, e = pcall(error, {code = 404})
ok --> false
e.code --> 404
```

`xpcall` accetta invece un gestore. Il gestore viene eseguito quando avviene l'errore, e il suo risultato diventa il valore dell'errore. In Lua 5.1, `xpcall` non passa argomenti extra alla funzione, quindi racchiudi la chiamata in una funzione:

```lua
local ok, msg = xpcall(function() error("boom", 0) end, function(e) return "handled: " .. e end)
ok --> false
msg --> "handled: boom"
```

## Verificare un valore con assert

`assert(value, message)` restituisce `value` quando è vero. Altrimenti solleva `message`. Usalo quando un fallimento deve fermare il programma:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
```

## I fallimenti previsti restituiscono un codice

Le funzioni che possono fallire per un motivo normale non sollevano errori. Restituiscono `nil`, un messaggio e un codice stabile. luna lo chiama la convenzione dell'errore, e ogni modulo di [`@std`](../std/index.md) la segue. Il codice dice al programma che cosa fare, e il messaggio è per le persone:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Quando non vuoi gestire il caso, `assert` trasforma il fallimento in un errore:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Un argomento sbagliato, come un numero dove dovrebbe esserci un percorso, è un bug nel tuo codice. La funzione solleva un errore per questo. [La libreria standard](../concepts/std.md) spiega la convenzione per intero.

Avanti: [Moduli e require](modules.md).
