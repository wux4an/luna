---
title: Repeteix una crida amb espera creixent
order: 30
---

# Repeteix una crida amb espera creixent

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

Cada intent fallit espera el doble que el anterior, de manera que un servei ocupat té més marge cada vegada. El nombre d'intents limita l'espera total, i una crida que falla sempre retorna `nil` després de l'últim intent.
