---
title: Exécuter du travail sur plusieurs threads
order: 70
---

# Exécuter du travail sur plusieurs threads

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

[`async.thread`] exécute une fonction dans un état Lua qui lui est propre, donc le travail se déroule à part du programme principal. La fonction est envoyée sous forme de bytecode et ne doit pas utiliser d'upvalues : la recette passe donc chaque entrée en argument.
