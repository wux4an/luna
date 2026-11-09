---
title: Converter CSV para JSON
order: 90
---

# Converter CSV para JSON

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

[`csv.decode`] com `header = true` gera uma tabela para cada linha, com os nomes das colunas como chaves. Os valores de CSV são texto, então a receita converte `age` para número antes de codificar as linhas.
