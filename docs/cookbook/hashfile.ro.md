---
title: Calculează hash-ul unui fișier mare pe bucăți
order: 80
---

# Calculează hash-ul unui fișier mare pe bucăți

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

`file:read` returnează cel mult 64 KiB o dată, deci un fișier de orice dimensiune încape în memorie. Calculatorul de hash își păstrează starea între bucăți, deci digestul este digestul întregului fișier.
