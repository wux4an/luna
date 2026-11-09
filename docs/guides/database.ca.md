---
title: Usa una base de dades
order: 170
---

# Usa una base de dades

[`@std.sqlite`] obre una base de dades SQLite i executa SQL en ella. [`@std.sql`] afegeix taules declarades en Lua, consultes que construeixes a partir d'elles, i migracions. Els dos funcionen amb un fitxer o amb `":memory:"`, una base de dades que viu només mentre dura el programa. Cada crida que pot fallar retorna `nil`, un missatge i un codi.

## Executa SQL

Obre la base de dades amb [`sqlite.open`], crea una taula amb `db:exec`, i insereix una fila amb `db:run`. Passa els valors com a arguments, amb `?` on van. Mai no enganxis un valor al text SQL tu mateix:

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

`db:run` retorna el nombre de files canviades i l'id de l'últim insert. `db:all` retorna una llista de files, on cada fila és una taula amb les seves columnes com a camps.

## Llegeix un valor o una fila

`db:value` retorna la primera columna de la primera fila. `db:one` retorna la primera fila, o `nil` quan no n'hi ha cap:

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL)"))
assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))

db:value("SELECT count(*) FROM users") --> 1
db:one("SELECT name FROM users WHERE id = ?", 1).name --> "Ana"
db:close()
```

## Agrupa canvis en una transacció

`db:transaction` executa una funció en una transacció. Els canvis es conserven quan la funció retorna. Es desfan quan llança un error, així que o es fan tots els passos o no se'n fa cap:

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

## Declara taules en Lua

[`@std.sql`] construeix la taula a partir d'una descripció, així no has d'escriure-hi el SQL. [`sql.table`] rep el nom i les columnes. [`sql.open`] rep la URL de la base de dades i les taules en `schema`, i `db:sync` crea les taules que encara no existeixen:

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

Les condicions són taules amb els noms de les columnes com a claus. El text d'una condició es comprova contra la taula, així que una columna mal escrita és un error abans que s'executi cap SQL.

## Aplica migracions

Una migració és un fitxer Lua que es diu `NNNN_name.lua`. Retorna una taula amb el SQL de `up`, que fa el canvi, i de `down`, que el desfà. `db:migrate` aplica les migracions pendents, cadascuna en la seva pròpia transacció, en ordre numèric:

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

En un programa, guarda els fitxers en un directori i incrusta'ls amb [`@std.embed`], perquè el binari porti les seves migracions:

```lua no-run
local embed = require("@std.embed")
local sql = require("@std.sql")

local db = assert(sql.open("app.db"))
assert(db:migrate(embed.files("migrations/*.lua"), { dir = "migrations" }))
db:close()
```

## Què pot sortir malament

- `nil`, un missatge i un codi: llegeix el codi. `busy` vol dir que una altra connexió té la base de dades. Espera, o puja `busy_timeout` a [`sqlite.open`].
- Una sentència fallida dins de `db:transaction` desfa tota la transacció. La funció no pot ignorar l'error.
- Un `where` amb una columna mal escrita llança un error que n'indica el nom i suggereix el nom correcte.

## Vegeu també

- [Executa coses al mateix temps](tasks.md): compartir una base de dades entre tasques.
- [Serveix HTTP](server.md): gestors que llegeixen i escriuen la base de dades.
