---
title: Calcula el hash de un archivo grande por partes
order: 80
---

# Calcula el hash de un archivo grande por partes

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

`file:read` devuelve como máximo 64 KiB cada vez, así que un archivo de cualquier tamaño cabe en memoria. El hasher conserva su estado entre las partes, así que el resumen es el de todo el archivo.
