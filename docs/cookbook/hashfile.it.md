---
title: Calcola l'hash di un file grande a pezzi
order: 80
---

# Calcola l'hash di un file grande a pezzi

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

`file:read` restituisce al massimo 64 KiB alla volta, quindi un file di qualsiasi dimensione sta in memoria. L'hasher conserva il suo stato tra un pezzo e l'altro, quindi il digest è quello dell'intero file.
