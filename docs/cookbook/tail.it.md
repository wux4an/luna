---
title: Leggi le ultime righe di un file
order: 40
---

# Leggi le ultime righe di un file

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

Restano in memoria solo le ultime `last` righe, quindi il file può essere più grande della memoria della macchina. [`fs.lines`] legge una riga alla volta, il che mantiene semplice il ciclo.
