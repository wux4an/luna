---
title: Parar com segurança com Ctrl-C
order: 110
---

# Parar com segurança com Ctrl-C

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

O manipulador apenas define uma flag, então não faz nada que possa falhar dentro de um sinal. O laço verifica a flag a cada volta, o que permite ao programa fechar os seus arquivos antes de terminar.
