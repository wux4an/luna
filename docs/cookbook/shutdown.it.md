---
title: Fermati in modo pulito con Ctrl-C
order: 110
---

# Fermati in modo pulito con Ctrl-C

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

Il gestore si limita a impostare un flag, quindi non fa nulla che possa fallire dentro un segnale. Il ciclo controlla il flag a ogni giro, il che permette al programma di chiudere i suoi file prima di terminare.
