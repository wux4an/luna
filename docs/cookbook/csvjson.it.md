---
title: Converti CSV in JSON
order: 90
---

# Converti CSV in JSON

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

[`csv.decode`] con `header = true` dà una tabella per ogni riga, con i nomi delle colonne come chiavi. I valori CSV sono testo, quindi la ricetta converte `age` in un numero prima di codificare le righe.
