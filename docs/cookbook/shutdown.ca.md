---
title: Atura net amb Ctrl-C
order: 110
---

# Atura net amb Ctrl-C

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

El gestor només fixa un indicador, de manera que no fa res que pugui fallar dins d'un senyal. El bucle comprova l'indicador en cada torn, cosa que permet al programa tancar els seus fitxers abans d'acabar.
