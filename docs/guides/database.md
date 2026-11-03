---
title: Use a database
order: 170
---

# Use a database

[`@std.sqlite`] opens a SQLite database and runs SQL on it. [`@std.sql`] adds tables declared in Lua, queries that you build from them, and migrations. Both work with a file or with `":memory:"`, a database that lives only as long as the program. Each call that can fail returns `nil`, a message and a code.

## Run SQL

Open the database with [`sqlite.open`], create a table with `db:exec`, and insert a row with `db:run`. Pass the values as arguments, with `?` where they go. Never join a value into the SQL text yourself:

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

`db:run` returns the number of changed rows and the id of the last insert. `db:all` returns a list of rows, where each row is a table with its columns as fields.

## Read one value or one row

`db:value` returns the first column of the first row. `db:one` returns the first row, or `nil` when there is none:

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL)"))
assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))

db:value("SELECT count(*) FROM users") --> 1
db:one("SELECT name FROM users WHERE id = ?", 1).name --> "Ana"
db:close()
```

## Group changes in a transaction

`db:transaction` runs a function in a transaction. The changes are kept when the function returns. They are rolled back when it raises an error, so either all of the steps happen or none does:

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

## Declare tables in Lua

[`@std.sql`] builds the table from a description, so you do not write the SQL for it. [`sql.table`] takes the name and the columns. [`sql.open`] takes the database URL and the tables in `schema`, and `db:sync` creates the tables that do not exist yet:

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

Conditions are tables with the column names as keys. The text of a condition is checked against the table, so a misspelled column is an error before any SQL runs.

## Apply migrations

A migration is a Lua file named `NNNN_name.lua`. It returns a table with the SQL of `up`, which makes the change, and `down`, which undoes it. `db:migrate` applies the migrations that are pending, each in its own transaction, in order of their numbers:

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

In a program, keep the files in a directory and embed them with [`@std.embed`], so the binary carries its migrations:

```lua no-run
local embed = require("@std.embed")
local sql = require("@std.sql")

local db = assert(sql.open("app.db"))
assert(db:migrate(embed.files("migrations/*.lua"), { dir = "migrations" }))
db:close()
```

## What can go wrong

- `nil`, a message and a code: read the code. `busy` means another connection holds the database. Wait, or raise `busy_timeout` in [`sqlite.open`].
- A failed statement inside `db:transaction` rolls back the whole transaction. The function must not ignore the error.
- A `where` with a misspelled column raises an error that names the column and suggests the right name.

## See also

- [Run things at the same time](tasks.md): sharing one database between tasks.
- [Serve HTTP](server.md): handlers that read and write the database.
