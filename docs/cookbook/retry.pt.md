---
title: Repetir uma chamada com espera crescente
order: 30
---

# Repetir uma chamada com espera crescente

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

Cada tentativa falha espera o dobro da anterior, então um serviço ocupado ganha mais folga a cada vez. O número de tentativas limita a espera total, e uma chamada que falha sempre retorna `nil` após a última tentativa.
