---
title: Ler as últimas linhas de um arquivo
order: 40
---

# Ler as últimas linhas de um arquivo

```lua
local fs = require("@std.fs")

assert(fs.write("app.log", "one\ntwo\nthree\nfour\nfive\n"))

local last, tail = 3, {}
for line in fs.lines("app.log") do
  tail[#tail + 1] = line
  if #tail > last then table.remove(tail, 1) end
end
for _, line in ipairs(tail) do print(line) end
```

```text
three
four
five
```

Apenas as últimas `last` linhas ficam na memória, então o arquivo pode ser maior que a memória da máquina. [`fs.lines`] lê uma linha por vez, o que mantém o laço simples.
