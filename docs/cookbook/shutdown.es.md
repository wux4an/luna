---
title: Detente limpiamente con Ctrl-C
order: 110
---

# Detente limpiamente con Ctrl-C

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

El manejador solo cambia una bandera, así que no hace nada que pueda fallar dentro de una señal. El bucle comprueba la bandera en cada vuelta, lo que permite al programa cerrar sus archivos antes de terminar.
