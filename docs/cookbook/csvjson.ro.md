---
title: Convertește CSV în JSON
order: 90
---

# Convertește CSV în JSON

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

[`csv.decode`] cu `header = true` dă un tabel pentru fiecare rând, cu numele coloanelor drept chei. Valorile CSV sunt text, deci rețeta transformă `age` în număr înainte să codifice rândurile.
