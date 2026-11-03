---
title: Retry a call with backoff
order: 30
---

# Retry a call with backoff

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

Each failed try waits twice as long as the one before, so a busy service gets more room every time. The number of tries bounds the total wait, and a call that fails every time returns `nil` after the last try.
