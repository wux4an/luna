---
title: Usa un database
order: 170
---

# Usa un database

[`@std.sqlite`] apre un database SQLite ed esegue SQL su di esso. [`@std.sql`] aggiunge tabelle dichiarate in Lua, query costruite a partire da queste, e migrazioni. Entrambi funzionano con un file o con `":memory:"`, un database che vive solo quanto il programma. Ogni chiamata che può fallire restituisce `nil`, un messaggio e un codice.

## Esegui SQL

Apri il database con [`sqlite.open`], crea una tabella con `db:exec`, e inserisci una riga con `db:run`. Passa i valori come argomenti, con `?` dove vanno. Non inserire mai un valore nel testo SQL da solo:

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

`db:run` restituisce il numero di righe modificate e l'id dell'ultimo inserimento. `db:all` restituisce una lista di righe, dove ogni riga è una tabella con le sue colonne come campi.

## Leggi un valore o una riga

`db:value` restituisce la prima colonna della prima riga. `db:one` restituisce la prima riga, oppure `nil` quando non ce n'è nessuna:

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL)"))
assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))

db:value("SELECT count(*) FROM users") --> 1
db:one("SELECT name FROM users WHERE id = ?", 1).name --> "Ana"
db:close()
```

## Raggruppa le modifiche in una transazione

`db:transaction` esegue una funzione in una transazione. Le modifiche restano quando la funzione termina. Vengono annullate quando la funzione solleva un errore, così o avvengono tutti i passi o nessuno:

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

## Dichiara le tabelle in Lua

[`@std.sql`] costruisce la tabella a partire da una descrizione, così non scrivi tu l'SQL per essa. [`sql.table`] prende il nome e le colonne. [`sql.open`] prende l'URL del database e le tabelle in `schema`, e `db:sync` crea le tabelle che ancora non esistono:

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

Le condizioni sono tabelle con i nomi delle colonne come chiavi. Il testo di una condizione viene controllato contro la tabella, quindi una colonna scritta male è un errore prima che parta qualunque SQL.

## Applica le migrazioni

Una migrazione è un file Lua chiamato `NNNN_name.lua`. Restituisce una tabella con l'SQL di `up`, che esegue la modifica, e di `down`, che la annulla. `db:migrate` applica le migrazioni in sospeso, ognuna nella sua transazione, in ordine di numero:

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

In un programma, tieni i file in una directory e incorporali con [`@std.embed`], così il binario porta con sé le sue migrazioni:

```lua no-run
local embed = require("@std.embed")
local sql = require("@std.sql")

local db = assert(sql.open("app.db"))
assert(db:migrate(embed.files("migrations/*.lua"), { dir = "migrations" }))
db:close()
```

## Cosa può andare storto

- `nil`, un messaggio e un codice: leggi il codice. `busy` significa che un'altra connessione tiene occupato il database. Aspetta, oppure alza `busy_timeout` in [`sqlite.open`].
- Un'istruzione fallita dentro `db:transaction` annulla l'intera transazione. La funzione non deve ignorare l'errore.
- Un `where` con una colonna scritta male solleva un errore che nomina la colonna e suggerisce il nome giusto.

## Vedi anche

- [Esegui le cose nello stesso momento](tasks.md): condividere un database tra task.
- [Servi HTTP](server.md): handler che leggono e scrivono nel database.
