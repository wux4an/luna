---
title: Limit how often a call runs
order: 120
---

# Limit how often a call runs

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

The bucket gains `rate` tokens each second, up to `burst`, so short bursts pass and a steady flood waits. The clock is a parameter, so the recipe gives the same output every time; a real program passes [`time.monotonic`].
