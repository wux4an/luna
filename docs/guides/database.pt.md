---
title: Use um banco de dados
order: 170
---

# Use um banco de dados

[`@std.sqlite`] abre um banco de dados SQLite e executa SQL nele. [`@std.sql`] acrescenta tabelas declaradas em Lua, consultas montadas a partir delas e migrações. Ambos funcionam com um arquivo ou com `":memory:"`, um banco que existe apenas enquanto o programa roda. Cada chamada que pode falhar retorna `nil`, uma mensagem e um código.

## Execute SQL

Abra o banco com [`sqlite.open`], crie uma tabela com `db:exec` e insira uma linha com `db:run`. Passe os valores como argumentos, com `?` onde eles vão. Nunca junte um valor ao texto SQL você mesmo:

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

`db:run` retorna o número de linhas alteradas e o id da última inserção. `db:all` retorna uma lista de linhas, em que cada linha é uma tabela com as suas colunas como campos.

## Leia um valor ou uma linha

`db:value` retorna a primeira coluna da primeira linha. `db:one` retorna a primeira linha, ou `nil` quando não há nenhuma:

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open(":memory:"))
assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL)"))
assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))

db:value("SELECT count(*) FROM users") --> 1
db:one("SELECT name FROM users WHERE id = ?", 1).name --> "Ana"
db:close()
```

## Agrupe alterações em uma transação

`db:transaction` executa uma função em uma transação. As alterações são mantidas quando a função retorna. Elas são desfeitas quando ela levanta um erro, então ou todos os passos acontecem, ou nenhum acontece:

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

## Declare tabelas em Lua

[`@std.sql`] monta a tabela a partir de uma descrição, então você não escreve o SQL dela. [`sql.table`] recebe o nome e as colunas. [`sql.open`] recebe a URL do banco e as tabelas em `schema`, e `db:sync` cria as tabelas que ainda não existem:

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

As condições são tabelas com os nomes das colunas como chaves. O texto de uma condição é verificado contra a tabela, então uma coluna com erro de digitação é um erro antes de qualquer SQL rodar.

## Aplique migrações

Uma migração é um arquivo Lua chamado `NNNN_name.lua`. Ele retorna uma tabela com o SQL de `up`, que faz a mudança, e de `down`, que a desfaz. `db:migrate` aplica as migrações pendentes, cada uma na sua própria transação, em ordem de número:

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

Em um programa, guarde os arquivos em um diretório e embuta-os com [`@std.embed`], para que o binário carregue as suas migrações:

```lua no-run
local embed = require("@std.embed")
local sql = require("@std.sql")

local db = assert(sql.open("app.db"))
assert(db:migrate(embed.files("migrations/*.lua"), { dir = "migrations" }))
db:close()
```

## O que pode dar errado

- `nil`, uma mensagem e um código: leia o código. `busy` significa que outra conexão ocupa o banco. Espere, ou aumente `busy_timeout` em [`sqlite.open`].
- Um comando com falha dentro de `db:transaction` desfaz a transação inteira. A função não pode ignorar o erro.
- Um `where` com uma coluna com erro de digitação levanta um erro que nomeia a coluna e sugere o nome certo.

## Veja também

- [Execute tarefas ao mesmo tempo](tasks.md): compartilhar um banco entre tarefas.
- [Sirva HTTP](server.md): handlers que leem e escrevem no banco.
