---
title: Moduli e require
order: 80
---

# Moduli e require

Alla fine di questa pagina sai dividere un programma in file, sai dove luna li cerca, e sai eseguire codice nel suo ambiente.

## Un modulo è un file che restituisce un valore

Un modulo è un file Lua che restituisce un valore, di solito una tabella di funzioni. Le locali restano private; solo la tabella restituita è pubblica. Non creare globali in un modulo.

```lua no-run
-- greet.lua
local greet = {}

function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Salvalo accanto allo script e caricalo con `require("greet")`. Un punto nel nome indica una directory: `require("util.text")` carica `util/text.lua`.

## Dove guarda luna

In `luna run`, luna cerca nella directory dello script e nella directory `lib/`, e da nessun'altra parte del disco. La ricerca parte dallo script, non dalla tua directory di lavoro. In un progetto creato con [`luna init`](../start/project.md), `src/main.lua` carica `src/greet.lua` nello stesso modo, e `luna test` aggiunge la stessa directory. [Progetti e radici](../concepts/roots.md) contiene i dettagli. Un modulo mancante solleva un errore che elenca i posti cercati:

```lua
require("not_a_module") --> error: module 'not_a_module' not found
```

## Caricare una sola volta

Il primo `require` esegue il file e memorizza il suo risultato in `package.loaded`. Le chiamate successive restituiscono il valore memorizzato. `package.preload` contiene funzioni di caricamento che vengono eseguite prima di qualsiasi ricerca su file. Un modulo che non restituisce nulla viene memorizzato come `true`:

```lua
local loads = 0
package.preload["settings"] = function()
  loads = loads + 1
  return {port = 8080}
end

require("settings") == require("settings") --> true
loads --> 1
```

Due moduli che si richiedono a vicenda in un ciclo ottengono una tabella incompleta: sposta il codice condiviso in un terzo modulo.

## Moduli standard

I moduli che arrivano con luna sono `@std.<name>`, e `std.<name>` è un alias dello stesso modulo. In un binario creato con `luna build`, sono dentro il binario. Ogni modulo ha una pagina nella [libreria standard](../std/index.md):

```lua
local json = require("@std.json")
require("std.json") == json --> true
```

## Codice da stringhe e ambienti

`loadstring(text, name)` compila un testo e restituisce una funzione, oppure `nil` e un messaggio. `loadfile` fa lo stesso con un file, e `dofile` lo esegue anche. In Lua 5.1 ogni funzione ha un ambiente, la tabella in cui vivono i suoi nomi globali (di default `_G`). `setfenv(f, env)` lo cambia e `getfenv(f)` lo legge, ed è così che esegui codice in una sandbox:

```lua
local chunk = assert(loadstring("answer = 42; return answer"))
local env = {}
setfenv(chunk, env)
chunk() --> 42
env.answer --> 42
answer --> nil
```

Un ambiente vuoto nasconde ogni funzione, anche `print`: copia dentro i nomi che vuoi consentire. La funzione Lua 5.1 `module(name, ...)` crea globali e le versioni successive l'hanno rimossa. Restituisci una tabella.

Avanti: [Metatabelle e oggetti](objects.md).
