---
title: Calculer le hachage d'un gros fichier par morceaux
order: 80
---

# Calculer le hachage d'un gros fichier par morceaux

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

`file:read` renvoie au plus 64 KiB à la fois, donc un fichier de n'importe quelle taille tient en mémoire. Le calculateur garde son état entre les morceaux, donc l'empreinte est celle de tout le fichier.
