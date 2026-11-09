---
title: Folosește o bază de date
order: 170
---

# Folosește o bază de date

[`@std.sqlite`] deschide o bază de date SQLite și rulează SQL pe ea. [`@std.sql`] adaugă tabele declarate în Lua, interogări pe care le construiești din ele și migrări. Ambele funcționează cu un fișier sau cu `":memory:"`, o bază de date care trăiește atât cât programul. Fiecare apel care poate eșua returnează `nil`, un mesaj și un cod.

## Rulează SQL

Deschide baza cu [`sqlite.open`], creează un tabel cu `db:exec` și inserează un rând cu `db:run`. Dă valorile ca argumente, cu `?` acolo unde merg. Nu lipi niciodată singur o valoare în textul SQL:

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL)"))

local result = assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))
result.changes --> 1

local rows = assert(db:all("SELECT id, name FROM users"))
rows[1].name --> "Ana"
db:close()
```

`db:run` returnează numărul de rânduri modificate și id-ul ultimei inserări. `db:all` returnează o listă de rânduri, unde fiecare rând este un tabel cu coloanele ca câmpuri.

## Citește o valoare sau un rând

`db:value` returnează prima coloană a primului rând. `db:one` returnează primul rând, sau `nil` când nu există niciunul:

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL)"))
assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))

db:value("SELECT count(*) FROM users") --> 1
db:one("SELECT name FROM users WHERE id = ?", 1).name --> "Ana"
db:close()
```

## Grupează modificările într-o tranzacție

`db:transaction` rulează o funcție într-o tranzacție. Modificările se păstrează când funcția se termină. Ele sunt anulate când funcția ridică o eroare, deci fie se fac toți pașii, fie niciunul:

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE accounts (id INTEGER PRIMARY KEY, balance INTEGER NOT NULL)"))
assert(db:run("INSERT INTO accounts (balance) VALUES (?)", 100))

pcall(function()
  db:transaction(function(tx)
    tx:run("UPDATE accounts SET balance = balance - ? WHERE id = 1", 150)
    error("not enough money")
  end)
end)

db:value("SELECT balance FROM accounts WHERE id = 1") --> 100
db:close()
```

## Declară tabele în Lua

[`@std.sql`] construiește tabelul dintr-o descriere, deci nu scrii SQL-ul pentru el. [`sql.table`] primește numele și coloanele. [`sql.open`] primește adresa bazei și tabelele în `schema`, iar `db:sync` creează tabelele care nu există încă:

```lua
local sql = require("@std.sql")

local users = sql.table("users", {
  id = sql.id(),
  email = sql.text({ unique = true }),
  name = sql.text(),
})

local db = assert(sql.open("sqlite::memory:", { schema = { users } }))
assert(db:sync())

assert(db:insert(users, { email = "ana@example.com", name = "Ana" }))
local row = assert(db:first(users:where({ email = "ana@example.com" })))
row.name --> "Ana"
db:close()
```

Condițiile sunt tabele cu numele coloanelor drept chei. Textul unei condiții este verificat față de tabel, deci o coloană scrisă greșit este o eroare înainte ca orice SQL să ruleze.

## Aplică migrări

O migrare este un fișier Lua numit `NNNN_name.lua`. Returnează un tabel cu SQL-ul lui `up`, care face schimbarea, și `down`, care o anulează. `db:migrate` aplică migrările în așteptare, fiecare în propria tranzacție, în ordinea numerelor lor:

```lua
local sql = require("@std.sql")
local db = assert(sql.open("sqlite::memory:"))

assert(db:migrate({
  ["0001_init.lua"] = [[return {
    up = "CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL) STRICT;",
    down = "DROP TABLE users;",
  }]],
}))
db:close()
```

Într-un program, ține fișierele într-un director și încorporează-le cu [`@std.embed`], ca binarul să își poarte migrările:

```lua no-run
local embed = require("@std.embed")
local sql = require("@std.sql")

local db = assert(sql.open("app.db"))
assert(db:migrate(embed.files("migrations/*.lua"), { dir = "migrations" }))
db:close()
```

## Ce poate merge prost

- `nil`, un mesaj și un cod: citește codul. `busy` înseamnă că o altă conexiune ține baza. Așteaptă, sau mărește `busy_timeout` în [`sqlite.open`].
- O instrucțiune eșuată în `db:transaction` anulează toată tranzacția. Funcția nu trebuie să ignore eroarea.
- Un `where` cu o coloană scrisă greșit ridică o eroare care numește coloana și sugerează numele corect.

## Vezi și

- [Rulează lucruri în același timp](tasks.md): partajarea unei baze de date între task-uri.
- [Servește HTTP](server.md): handler-e care citesc și scriu în baza de date.
