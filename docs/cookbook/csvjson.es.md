---
title: Convierte CSV a JSON
order: 90
---

# Convierte CSV a JSON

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

[`csv.decode`] con `header = true` da una tabla por cada fila, con los nombres de las columnas como claves. Los valores CSV son texto, así que la receta convierte `age` a número antes de codificar las filas.
