---
title: Executa treball en diversos fils
order: 70
---

# Executa treball en diversos fils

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

[`async.thread`] executa una funció en un estat de Lua propi, de manera que el treball es fa a part del programa principal. La funció s'envia com a bytecode i no pot fer servir upvalues, de manera que la recepta passa cada entrada com a argument.
