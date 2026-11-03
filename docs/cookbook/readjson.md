---
title: Read a JSON file into a table
order: 10
---

# Read a JSON file into a table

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

`json.decode` returns `nil` and a message for text that is not JSON, so the recipe checks the result before it reads a field. A `null` in the file becomes [`json.null`], not `nil`, so its key stays in the table.
