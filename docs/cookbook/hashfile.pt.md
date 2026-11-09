---
title: Calcular o hash de um arquivo grande por partes
order: 80
---

# Calcular o hash de um arquivo grande por partes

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

`file:read` retorna no máximo 64 KiB por vez, então um arquivo de qualquer tamanho cabe na memória. O hasher mantém o seu estado entre as partes, então o digest é o digest do arquivo inteiro.
