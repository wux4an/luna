---
title: Limiter la fréquence d'un appel
order: 120
---

# Limiter la fréquence d'un appel

```lua
local function limiter(rate, burst, now)
  local tokens, last = burst, now()
  return function()
    local t = now()
    tokens = math.min(burst, tokens + (t - last) * rate)
    last = t
    if tokens >= 1 then
      tokens = tokens - 1
      return true
    end
    return false
  end
end

local clock = 0
local allow = limiter(2, 3, function() return clock end)
for _ = 1, 5 do
  io.write(allow() and "yes " or "no ")
end
clock = 1
print(allow() and "yes" or "no")
```

```text
yes yes yes no no yes
```

Le seau gagne `rate` tokens chaque seconde, jusqu'à `burst`. Ainsi, les courtes rafales passent, et un flux continu attend. L'horloge est un paramètre, donc la recette donne la même sortie à chaque fois ; un vrai programme passe [`time.monotonic`].
