---
title: Run work on several threads
order: 70
---

# Run work on several threads

```lua
local async = require("@std.async")

local function square(n)
  return n * n
end

local tasks = {}
for i = 1, 4 do
  tasks[i] = async.thread(square, i)
end

local total = 0
for _, task in ipairs(tasks) do
  total = total + task:wait()
end
print(total)
```

```text
30
```

[`async.thread`] runs a function in a Lua state of its own, so the work runs apart from the main program. The function is sent as bytecode and must not use upvalues, so the recipe passes each input as an argument.
