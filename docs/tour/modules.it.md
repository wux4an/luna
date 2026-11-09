---
title: Moduli e require
order: 60
---

# Moduli e require

Un modulo è un file Lua che restituisce un valore, di solito una tabella di funzioni. `require` carica un modulo per nome, lo esegue una sola volta e conserva il risultato. Questo file è un modulo:

```lua no-run
-- greet.lua
local greet = {}

--- Greets someone by name.
function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Salvalo accanto al tuo script. Lo script lo carica con `require("greet")`, che indica il file `greet.lua`. Un punto nel nome indica una cartella: `require("util.text")` carica `util/text.lua`. Luna cerca nella cartella dello script e nella sua cartella `lib/`.

In un progetto creato con [`luna init`](../start/project.md), `src/main.lua` carica `src/greet.lua` nello stesso modo, perché entrambi i file sono in `src/`.

## Caricamento una sola volta

La seconda `require` di un nome non esegue di nuovo il file. Restituisce la tabella che ha prodotto la prima chiamata:

```lua
local json = require("@std.json")
local again = require("@std.json")
json == again --> true
```

## Moduli standard

I moduli che arrivano con luna si chiamano `@std.<name>`. Il nome `std.<name>` è un alias dello stesso modulo, quindi entrambe le forme restituiscono una sola tabella:

```lua
local json = require("@std.json")
local alias = require("std.json")
alias == json --> true
type(json.encode) --> "function"
```

Queste pagine scrivono i moduli standard come [`@std.json`] o [`@std.fs`]. Ogni modulo ha la sua pagina nella [libreria standard](../std/index.md).

Avanti: [Metatabelle e oggetti](objects.md).
