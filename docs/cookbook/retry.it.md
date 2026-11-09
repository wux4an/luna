---
title: Ripeti una chiamata con attesa crescente
order: 30
---

# Ripeti una chiamata con attesa crescente

```lua
local time = require("@std.time")

local attempts = 0
local function flaky()
  attempts = attempts + 1
  if attempts < 3 then return nil, "busy" end
  return "done"
end

local function retry(fn, tries)
  local delay = 0.01
  for i = 1, tries do
    local value = fn()
    if value then return value, i end
    if i < tries then time.sleep(delay) end
    delay = delay * 2
  end
  return nil, "gave up"
end

local value, tries = retry(flaky, 5)
print(value, tries)
```

```text
done	3
```

Ogni tentativo fallito attende il doppio del precedente, quindi un servizio occupato ha più margine ogni volta. Il numero di tentativi limita l'attesa totale, e una chiamata che fallisce sempre restituisce `nil` dopo l'ultimo tentativo.
