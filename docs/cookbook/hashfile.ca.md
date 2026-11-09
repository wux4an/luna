---
title: Calcula el hash d'un fitxer gran per parts
order: 80
---

# Calcula el hash d'un fitxer gran per parts

```lua
local crypto = require("@std.crypto")
local fs = require("@std.fs")

assert(fs.write("big.bin", string.rep("luna\n", 20000)))

local file = assert(fs.open("big.bin", "r"))
local hasher = crypto.hasher("sha256")
while true do
  local chunk = file:read(65536)
  if not chunk then break end
  hasher:update(chunk)
end
file:close()
print(hasher:digest())
```

```text
e7455fdf01f0819ee3453832c4fa44aaae25e455e67d306756d7430c0c55a176
```

`file:read` retorna com a màxim 64 KiB cada vegada, de manera que un fitxer de qualsevol mida cap a la memòria. El hasher manté el seu estat entre les parts, de manera que el resum és el del fitxer complet.
