---
title: Limitează cât de des rulează un apel
order: 120
---

# Limitează cât de des rulează un apel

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

Cupa câștigă `rate` jetoane pe secundă, până la `burst`, deci exploziile scurte trec, iar un flux constant așteaptă. Ceasul este un parametru, deci rețeta dă același rezultat de fiecare dată; un program real trece [`time.monotonic`].
