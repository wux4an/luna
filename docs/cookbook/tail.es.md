---
title: Lee las últimas líneas de un archivo
order: 40
---

# Lee las últimas líneas de un archivo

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

Solo las últimas `last` líneas permanecen en memoria, así que el archivo puede ser más grande que la memoria de la máquina. [`fs.lines`] lee una línea cada vez, lo que mantiene el bucle sencillo.
