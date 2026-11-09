---
title: Citește ultimele linii ale unui fișier
order: 40
---

# Citește ultimele linii ale unui fișier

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

Doar ultimele `last` linii rămân în memorie, deci fișierul poate fi mai mare decât memoria mașinii. [`fs.lines`] citește câte o linie, ceea ce păstrează bucla simplă.
