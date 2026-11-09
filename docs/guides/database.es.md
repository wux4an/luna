---
title: Usar una base de datos
order: 170
---

# Usar una base de datos

[`@std.sqlite`] abre una base de datos SQLite y ejecuta SQL en ella. [`@std.sql`] añade tablas declaradas en Lua, consultas que construyes a partir de ellas, y migraciones. Ambos funcionan con un archivo o con `":memory:"`, una base de datos que vive solo mientras dura el programa. Cada llamada que puede fallar devuelve `nil`, un mensaje y un código.

## Ejecutar SQL

Abre la base de datos con [`sqlite.open`], crea una tabla con `db:exec` e inserta una fila con `db:run`. Pasa los valores como argumentos, con `?` donde van. Nunca pegues tú mismo un valor en el texto SQL:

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

`db:run` devuelve el número de filas cambiadas y el id de la última inserción. `db:all` devuelve una lista de filas, donde cada fila es una tabla con sus columnas como campos.

## Leer un valor o una fila

`db:value` devuelve la primera columna de la primera fila. `db:one` devuelve la primera fila, o `nil` si no hay ninguna:

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL)"))
assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))

db:value("SELECT count(*) FROM users") --> 1
db:one("SELECT name FROM users WHERE id = ?", 1).name --> "Ana"
db:close()
```

## Agrupar cambios en una transacción

`db:transaction` ejecuta una función dentro de una transacción. Los cambios se conservan cuando la función termina. Se deshacen cuando lanza un error, así que o se hacen todos los pasos, o no se hace ninguno:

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

## Declarar tablas en Lua

[`@std.sql`] construye la tabla a partir de una descripción, así que no escribes el SQL para ella. [`sql.table`] toma el nombre y las columnas. [`sql.open`] toma la URL de la base de datos y las tablas en `schema`, y `db:sync` crea las tablas que todavía no existen:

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

Las condiciones son tablas con los nombres de las columnas como claves. El texto de una condición se revisa contra la tabla, así que una columna mal escrita es un error antes de ejecutar cualquier SQL.

## Aplicar migraciones

Una migración es un archivo Lua llamado `NNNN_name.lua`. Devuelve una tabla con el SQL de `up`, que hace el cambio, y el de `down`, que lo deshace. `db:migrate` aplica las migraciones pendientes, cada una en su propia transacción, en orden según sus números:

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

En un programa, guarda los archivos en un directorio e incrústalos con [`@std.embed`], para que el binario lleve sus migraciones:

```lua no-run
local embed = require("@std.embed")
local sql = require("@std.sql")

local db = assert(sql.open("app.db"))
assert(db:migrate(embed.files("migrations/*.lua"), { dir = "migrations" }))
db:close()
```

## Qué puede salir mal

- `nil`, un mensaje y un código: lee el código. `busy` significa que otra conexión tiene la base de datos. Espera, o sube `busy_timeout` en [`sqlite.open`].
- Una sentencia que falla dentro de `db:transaction` deshace toda la transacción. La función no debe ignorar el error.
- Un `where` con una columna mal escrita lanza un error que nombra la columna y sugiere el nombre correcto.

## Ver también

- [Ejecutar tareas al mismo tiempo](tasks.md): compartir una base de datos entre tareas.
- [Servir HTTP](server.md): manejadores que leen y escriben la base de datos.
