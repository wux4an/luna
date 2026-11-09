---
title: Limita la frequenza di una chiamata
order: 120
---

# Limita la frequenza di una chiamata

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

Il secchio guadagna `rate` gettoni al secondo, fino a `burst`, quindi le brevi raffiche passano e un flusso costante aspetta. L'orologio è un parametro, quindi la ricetta dà lo stesso output ogni volta; un programma reale passa [`time.monotonic`].
