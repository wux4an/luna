---
title: Rulează lucru pe mai multe fire
order: 70
---

# Rulează lucru pe mai multe fire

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

[`async.thread`] rulează o funcție într-o stare Lua proprie, deci lucrul rulează separat de programul principal. Funcția se trimite ca bytecode și nu trebuie să folosească upvalue-uri, deci rețeta trimite fiecare intrare ca argument.
