---
title: Réessayer un appel avec une attente croissante
order: 30
---

# Réessayer un appel avec une attente croissante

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

Chaque essai échoué attend deux fois plus longtemps que le précédent, donc un service occupé reçoit plus de marge à chaque fois. Le nombre d'essais borne l'attente totale, et un appel qui échoue à chaque fois renvoie `nil` après le dernier essai.
