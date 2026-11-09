---
title: Limita cada cuánto se ejecuta una llamada
order: 120
---

# Limita cada cuánto se ejecuta una llamada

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

El cubo gana `rate` fichas cada segundo, hasta `burst`, así que las ráfagas cortas pasan y un flujo constante espera. El reloj es un parámetro, así que la receta da la misma salida cada vez; un programa real pasa [`time.monotonic`].
