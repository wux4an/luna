---
title: Convert CSV to JSON
order: 90
---

# Convert CSV to JSON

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

[`csv.decode`] with `header = true` gives one table for each row, with the column names as keys. CSV values are text, so the recipe converts `age` to a number before it encodes the rows.
