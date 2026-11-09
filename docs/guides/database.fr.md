---
title: Utiliser une base de données
order: 170
---

# Utiliser une base de données

[`@std.sqlite`] ouvre une base de données SQLite et exécute du SQL dessus. [`@std.sql`] ajoute des tables déclarées en Lua, des requêtes que vous construisez à partir d'elles, et des migrations. Les deux fonctionnent avec un fichier ou avec `":memory:"`, une base qui ne vit que le temps du programme. Chaque appel qui peut échouer renvoie `nil`, un message et un code.

## Exécuter du SQL

Ouvrez la base avec [`sqlite.open`], créez une table avec `db:exec`, et insérez une ligne avec `db:run`. Passez les valeurs en arguments, avec `?` à leur place. Ne collez jamais une valeur dans le texte SQL vous-même :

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

`db:run` renvoie le nombre de lignes modifiées et l'identifiant de la dernière insertion. `db:all` renvoie une liste de lignes, où chaque ligne est une table dont les colonnes sont des champs.

## Lire une valeur ou une ligne

`db:value` renvoie la première colonne de la première ligne. `db:one` renvoie la première ligne, ou `nil` s'il n'y en a aucune :

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL)"))
assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))

db:value("SELECT count(*) FROM users") --> 1
db:one("SELECT name FROM users WHERE id = ?", 1).name --> "Ana"
db:close()
```

## Grouper des modifications dans une transaction

`db:transaction` exécute une fonction dans une transaction. Les modifications sont gardées quand la fonction se termine normalement. Elles sont annulées quand elle lève une erreur : soit toutes les étapes ont lieu, soit aucune :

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

## Déclarer des tables en Lua

[`@std.sql`] construit la table à partir d'une description, pour que vous n'ayez pas à écrire le SQL. [`sql.table`] prend le nom et les colonnes. [`sql.open`] prend l'URL de la base et les tables dans `schema`, et `db:sync` crée les tables qui n'existent pas encore :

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

Les conditions sont des tables dont les clés sont les noms de colonnes. Le texte d'une condition est vérifié par rapport à la table : une colonne mal orthographiée est une erreur, avant toute exécution de SQL.

## Appliquer des migrations

Une migration est un fichier Lua nommé `NNNN_name.lua`. Il renvoie une table avec le SQL de `up`, qui fait le changement, et de `down`, qui le défait. `db:migrate` applique les migrations en attente, chacune dans sa propre transaction, dans l'ordre de leurs numéros :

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

Dans un programme, gardez les fichiers dans un dossier et intégrez-les avec [`@std.embed`], pour que le binaire contienne ses migrations :

```lua no-run
local embed = require("@std.embed")
local sql = require("@std.sql")

local db = assert(sql.open("app.db"))
assert(db:migrate(embed.files("migrations/*.lua"), { dir = "migrations" }))
db:close()
```

## Ce qui peut mal tourner

- `nil`, un message et un code : lisez le code. `busy` signifie qu'une autre connexion tient la base. Attendez, ou augmentez `busy_timeout` dans [`sqlite.open`].
- Une instruction échouée dans `db:transaction` annule toute la transaction. La fonction ne doit pas ignorer l'erreur.
- Un `where` avec une colonne mal orthographiée lève une erreur qui nomme la colonne et propose le bon nom.

## Voir aussi

- [Exécuter des choses en même temps](tasks.md) : partager une base entre tâches.
- [Servir du HTTP](server.md) : des gestionnaires qui lisent et écrivent dans la base.
