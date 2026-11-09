---
title: Executar trabalho em várias threads
order: 70
---

# Executar trabalho em várias threads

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

[`async.thread`] executa uma função em um estado Lua próprio, então o trabalho roda separado do programa principal. A função é enviada como bytecode e não pode usar upvalues, então a receita passa cada entrada como argumento.
