---
title: Llegeix les darreres línies d'un fitxer
order: 40
---

# Llegeix les darreres línies d'un fitxer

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

Només les darreres `last` línies es queden a la memòria, de manera que el fitxer pot ser més gran que la memòria de la màquina. [`fs.lines`] llegeix una línia cada vegada, cosa que manté el bucle senzill.
