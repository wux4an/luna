---
title: Esegui lavoro su più thread
order: 70
---

# Esegui lavoro su più thread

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

[`async.thread`] esegue una funzione in uno stato Lua proprio, quindi il lavoro gira separatamente dal programma principale. La funzione viene inviata come bytecode e non deve usare upvalue, quindi la ricetta passa ogni input come argomento.
