---
title: Lire les dernières lignes d'un fichier
order: 40
---

# Lire les dernières lignes d'un fichier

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

Seules les `last` dernières lignes restent en mémoire, donc le fichier peut être plus gros que la mémoire de la machine. [`fs.lines`] lit une ligne à la fois, ce qui garde la boucle simple.
