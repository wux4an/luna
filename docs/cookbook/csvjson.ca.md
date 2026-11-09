---
title: Converteix CSV a JSON
order: 90
---

# Converteix CSV a JSON

```lua
-- Each row becomes a table, with the column names as its keys.
local csv = require("@std.csv")
local json = require("@std.json")

local text = "name,city,age\nAna,Madrid,36\nBo,\"Porto, PT\",41\n"
local rows = assert(csv.decode(text, { header = true }))
for _, row in ipairs(rows) do
  row.age = tonumber(row.age)
end
print(json.encode(rows))
```

```text
[{"age":36,"city":"Madrid","name":"Ana"},{"age":41,"city":"Porto, PT","name":"Bo"}]
```

[`csv.decode`] amb `header = true` dona una taula per a cada fila, amb els noms de columna com a claus. Els valors CSV són text, de manera que la recepta converteix `age` en un nombre abans de codificar les files.
