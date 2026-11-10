---
title: S'arrêter proprement avec Ctrl-C
order: 110
---

# S'arrêter proprement avec Ctrl-C

```lua
local signal = require("@std.signal")

local running = true
signal.on("INT", function()
  running = false
end)

local ticks = 0
while running do
  ticks = ticks + 1
  if ticks == 3 then signal.raise("INT") end
end
print("stopped after " .. ticks .. " ticks")
```

```text
stopped after 3 ticks
```

Le gestionnaire ne fait que mettre une variable à vrai, donc il ne fait rien qui puisse échouer à l'intérieur d'un signal. La boucle vérifie cette variable à chaque tour, ce qui permet au programme de fermer ses fichiers avant de se terminer.
