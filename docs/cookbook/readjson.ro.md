---
title: Citește un fișier JSON într-un tabel
order: 10
---

# Citește un fișier JSON într-un tabel

```lua
local fs = require("@std.fs")
local json = require("@std.json")

-- A file to read: in a real program, this file already exists.
assert(fs.write("config.json", '{"port": 8080, "debug": false, "hosts": ["a", "b"]}\n'))

local text, err = fs.read("config.json")
if not text then error(err) end

local config, problem = json.decode(text)
if not config then error(problem) end

print(config.port, config.debug, #config.hosts)
```

```text
8080	false	2
```

`json.decode` returnează `nil` și un mesaj pentru un text care nu este JSON, deci rețeta verifică rezultatul înainte să citească un câmp. Un `null` din fișier devine [`json.null`], nu `nil`, deci cheia lui rămâne în tabel.
