---
title: Limita cada quant s'executa una crida
order: 120
---

# Limita cada quant s'executa una crida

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

El dipòsit guanya `rate` tokens cada segon, fins a `burst`, de manera que les ràfegues curtes passen i un flux constant espera. El rellotge és un paràmetre, de manera que la recepta dona la mateixa sortida cada vegada; un programa real passa [`time.monotonic`].
