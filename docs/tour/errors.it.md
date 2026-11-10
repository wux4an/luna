---
title: Errori
order: 70
---

# Errori

Alla fine di questa pagina sai sollevare e catturare errori, allegare dati a un errore, e seguire la convenzione di luna per i fallimenti attesi. Un errore è una chiamata a `error`, e `pcall` è il `try`.

## Sollevare e catturare

`error(value)` srotola lo stack. Il valore può essere qualsiasi valore Lua. `pcall(f, ...)` restituisce `true` e i risultati di `f`, oppure `false` e il valore dell'errore. Un errore che nessuno cattura interrompe lo script: luna stampa il messaggio e un traceback, e termina con un codice diverso da zero:

```lua
pcall(error, "disk full", 0) --> false, "disk full"
pcall(function(a, b) return a + b end, 1, 2) --> true, 3
pcall(error, {code = 404}) --> false, {code = 404}
```

## Dove punta il messaggio

Per una stringa, `error` aggiunge la posizione di un punto dello stack di chiamate, scelto dal secondo argomento. Il livello `1` (quello predefinito) è la riga che ha chiamato `error`. Il livello `2` è la riga che ha chiamato la tua funzione, ed è quello giusto per i controlli sugli argomenti. Il livello `0` non aggiunge nulla:

```lua
local function check_port(port)
  if type(port) ~= "number" then error("port must be a number", 2) end
end

local ok, err = pcall(function() check_port("80") end)
err:match(":%d+: (.*)$") --> "port must be a number"
```

## Assert

`assert(value, message)` restituisce tutti i suoi argomenti quando `value` è vero. Altrimenti solleva `message`, oppure `"assertion failed!"`:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
assert(false) --> error: assertion failed!
```

## Gestori e rilancio

`xpcall(f, handler)` chiama `handler` nel punto dell'errore, prima che lo stack venga srotolato. Passa `debug.traceback` per ottenere lo stack. In Lua 5.1, `xpcall` non passa argomenti a `f`, quindi avvolgi la chiamata. Per gestire un errore solo in alcuni casi, catturalo e solleva di nuovo con livello `0`:

```lua
local ok, trace = xpcall(function() error("config.toml is missing", 0) end, debug.traceback)
trace:find("stack traceback:", 1, true) ~= nil --> true

local function parse(text)
  local ok, err = pcall(function()
    if text == "" then error("empty input", 0) end
    return text
  end)
  if not ok then error("parse failed: " .. err, 0) end
  return err
end
parse("") --> error: parse failed: empty input
```

## I fallimenti attesi restituiscono un codice

Una funzione che fallisce per un motivo normale, come un file mancante, non solleva un errore. Restituisce `nil`, un messaggio e un codice stabile. luna lo chiama convenzione degli errori, e ogni modulo [`@std`](../std/index.md) la segue. Il codice serve al tuo programma, e il messaggio serve alle persone:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Per fermarti a un fallimento, avvolgi la chiamata in `assert`; prende il messaggio come secondo argomento:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Un argomento sbagliato, come un numero dove ci vorrebbe un percorso, è un bug nel tuo codice, quindi la funzione solleva un errore. [La libreria standard](../concepts/std.md) spiega la convenzione per intero.

Avanti: [Moduli e require](modules.md).
