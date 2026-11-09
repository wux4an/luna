---
title: Reîncearcă un apel cu întârziere crescătoare
order: 30
---

# Reîncearcă un apel cu întârziere crescătoare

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

Fiecare încercare eșuată așteaptă de două ori mai mult decât cea dinainte, deci un serviciu ocupat primește mai mult spațiu de fiecare dată. Numărul de încercări limitează totalul așteptării, iar un apel care eșuează mereu returnează `nil` după ultima încercare.
