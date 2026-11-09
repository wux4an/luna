---
title: Concorrenza
order: 60
---

# Concorrenza

Luna esegue i task con [`@std.async`]. Un task è una funzione che può attendere qualcosa, come un timer, un file, un socket o un altro programma, mentre gli altri task continuano a girare. I task girano su un solo thread, a meno che tu non ne avvii uno di proposito con [`async.thread`]. Scrivi codice che si legge dall'alto in basso, e un'attesa appare come una normale chiamata.

Il design ha tre parti. Ognuna risponde a un problema che altri sistemi risolvono in un altro modo.

## Le attese fanno girare gli altri task

Una funzione che attende mantiene la sua firma ordinaria, dentro un task e fuori da un task. `time.sleep` è un esempio, e [`@std.process`] e [`@std.net`] attendono allo stesso modo. Quando il tuo codice principale attende, luna fa girare gli altri task finché l'attesa non finisce. Non scrivi un ciclo di eventi. Alcuni linguaggi segnano queste funzioni con una parola chiave come `async`. Lua non ha una parola chiave del genere, quindi luna lascia la funzione com'è.

## I gruppi chiudono i loro task

Il `group` di [`@std.async`] avvia dei task e attende che finiscano tutti. Restituisce i loro risultati nell'ordine in cui li hai avviati, non nell'ordine in cui sono terminati:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function() time.sleep(0.2) return "slow" end)
  g:spawn(function() time.sleep(0.05) return "fast" end)
end)
results[1] --> "slow"
results[2] --> "fast"
```

Quando un task fallisce, il gruppo annulla gli altri e solleva l'errore. Un task fratello che attende cinque secondi non ritarda il fallimento. La stessa regola impedisce a un task di sopravvivere al codice che lo ha avviato.

[`async.timeout`] esegue una funzione con un limite di tempo. Restituisce `nil`, un messaggio e il codice `timeout` quando il tempo scade:

```lua
local async = require("@std.async")
local time = require("@std.time")

local value, message, code = async.timeout(0.05, function() time.sleep(1) return "late" end)
value --> nil
code --> "timeout"
```

## Dove può avvenire un'attesa

Un'attesa funziona dentro un task, dentro una coroutine e dentro `pcall`. Il runtime di luna lascia passare un'attesa attraverso `pcall` e `coroutine.wrap`, quindi un `pcall` attorno a un'attesa non la blocca:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function()
    local ok, value = pcall(function()
      time.sleep(0.05)
      return "waited"
    end)
    return value
  end)
end)
results[1] --> "waited"
```

Un'attesa non può avvenire nell'iteratore di un ciclo `for` generico, né in un metametodo. Lua 5.1 chiama questi punti dal C, e una chiamata C non può cedere il controllo. Luna segnala il problema con un messaggio chiaro:

```lua
local async = require("@std.async")
local time = require("@std.time")

local function next_item()
  time.sleep(0.01)
  return nil
end

async.group(function(g)
  g:spawn(function()
    for _ in next_item do end
  end)
end) --> error: cannot wait inside a for iterator
```

La soluzione è chiamare tu l'iteratore in un ciclo `while`, così l'attesa avviene in codice normale.

Vedi anche: [Coroutine](../tour/coroutines.md) per il meccanismo alla base, e [Attese attraverso pcall](../curiosities/yields.md) per come luna lascia passare un'attesa attraverso `pcall`.
