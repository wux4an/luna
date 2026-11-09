---
title: Limitar a frequência de uma chamada
order: 120
---

# Limitar a frequência de uma chamada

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

O balde ganha `rate` fichas a cada segundo, até `burst`, então rajadas curtas passam e um fluxo constante espera. O relógio é um parâmetro, então a receita dá a mesma saída sempre; um programa real passa [`time.monotonic`].
