---
title: Convertir un CSV en JSON
order: 90
---

# Convertir un CSV en JSON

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

[`csv.decode`] avec `header = true` donne une table pour chaque ligne, avec les noms de colonnes comme clés. Les valeurs CSV sont du texte, donc la recette convertit `age` en nombre avant d'encoder les lignes.
