---
title: Ejecuta trabajo en varios hilos
order: 70
---

# Ejecuta trabajo en varios hilos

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

[`async.thread`] ejecuta una función en un estado de Lua propio, así que el trabajo corre aparte del programa principal. La función se envía como bytecode y no puede usar upvalues, así que la receta pasa cada entrada como argumento.
