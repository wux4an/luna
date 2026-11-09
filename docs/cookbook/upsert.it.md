---
title: Inserisci una riga o aggiornala
order: 60
---

# Inserisci una riga o aggiornala

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE prices (sku TEXT PRIMARY KEY, cents INTEGER NOT NULL)"))

local function upsert(sku, cents)
  return db:run(
    "INSERT INTO prices (sku, cents) VALUES (?, ?) " ..
    "ON CONFLICT (sku) DO UPDATE SET cents = excluded.cents",
    sku, cents)
end

assert(upsert("apple", 120))
assert(upsert("pear", 90))
assert(upsert("apple", 135))

for _, row in ipairs(assert(db:all("SELECT sku, cents FROM prices ORDER BY sku"))) do
  print(row.sku, row.cents)
end
db:close()
```

```text
apple	135
pear	90
```

`ON CONFLICT ... DO UPDATE` inserisce o aggiorna la riga con una sola istruzione, quindi due passi non possono entrare in conflitto. La `PRIMARY KEY` rende unica la chiave, cosa che la clausola di conflitto richiede.
