---
title: Reintenta una llamada con espera creciente
order: 30
---

# Reintenta una llamada con espera creciente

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

Cada intento fallido espera el doble que el anterior, así que un servicio ocupado tiene más margen cada vez. El número de intentos acota la espera total, y una llamada que falla siempre devuelve `nil` después del último intento.
