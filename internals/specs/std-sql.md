# Spec: `@std.sql`

Status: **implemented** (2026-10-19); approved 2026-10-13, revised
after an adversarial review (decision 7). From the SQL design session (map: tasks/archive/std-maps/std-4-network.md,
decisions 15–21) and the user's choices of 2026-10-13: a pool with one
writer at a time, times as ISO 8601 text in Lua, the whole first version
(`sync` and `diff` included, destructive changes too), row types through
annotations where LuaLS can follow them plus row classes the program
declares. Round 4 (id `std-sql`, over `std-sqlite`, `std-schema`,
`std-embed`, `std-cli`, `std-log`).

## Objective

A database layer that needs no SQL knowledge and hides nothing: tables
declared in Lua, queries as chained values that touch the database only
when given to `db`, relations loaded without N+1, writes that return
what they wrote, errors that explain without leaking data, transactions
that cannot be left half done, and migrations that live inside the
program. Protections are on by default and one switch gives SQL as it
is. `@std.sql` speaks to any database through a driver contract; SQLite
(`@std.sqlite`) is the driver included.

## Tech stack

- Lua only, over `@std.sqlite` (the driver included), `@std.json` (json
  columns), `@std.schema` (validation), `@std.log` (`log = true`),
  `@std.cli` (`sql.command`), `@std.async` when the program loaded it
  (checked at each call; never required), `@std.embed`'s file systems for
  migrations, `@std.crypto` (SHA-256 of migration files).
- Internal parts (`src/std/sql/internal/`): `schema` (tables, columns,
  relations, DDL), `query` (chained queries, conditions), `compile` (SQL
  text and values, per dialect), `values` (Lua ↔ column values),
  `pool` (connections, the writer's turn), `errors` (explained errors),
  `migrate` (migrations and their lock), `diff` (introspection, `sync`,
  `diff`, rebuilds), `command` (the CLI group), `sqlite` (the SQLite
  driver over `@std.sqlite`).

## API

### Tables

```lua
local sql = require("@std.sql")

---@class User                                -- optional: a row class for LuaLS (see "Row types")
---@field id integer
---@field email string
---@field age integer?

---@type std.sql.Table<User>
local users = sql.table("users", {
    id = sql.id(),
    email = sql.text{unique = true, validate = schema.string({pattern = "^[^@]+@[^@]+$"})},
    name = sql.text(),
    age = sql.integer{null = true, check = "age >= 0"},
    role = sql.enum({"reader", "writer", "admin"}, {default = "reader"}),
    settings = sql.json{default = sql.json_object()},
    password_hash = sql.text{hidden = true},
    created_at = sql.time{default = sql.now},
}, {
    indexes = {{"role", "created_at"}},
    before_insert = function(row) row.email = row.email:lower() end,
})

local posts = sql.table("posts", {
    id = sql.id(),
    author_id = sql.ref("users", {on_delete = "cascade"}),
    parent_id = sql.ref("posts", {null = true, on_delete = "set_null"}),  -- by name: self and mutual references
    title = sql.text(),
    published = sql.boolean{default = false},
    created_at = sql.time{default = sql.now},
})

users:has_many("posts", posts, "author_id")
posts:belongs_to("author", users, "author_id")
```

Column types and what Lua sees:

| Constructor | SQLite | Lua value |
|---|---|---|
| `sql.id()` | `INTEGER PRIMARY KEY` (ids of deleted rows may be reused; `{autoincrement = true}` never reuses) | integer |
| `sql.integer` | `INTEGER` | integer (an `@std.int64` past 2^53) |
| `sql.number` | `REAL` | number |
| `sql.text` | `TEXT` | string |
| `sql.boolean` | `INTEGER` 0/1, `CHECK (x IN (0, 1))` | boolean |
| `sql.time` | `TEXT`, always `YYYY-MM-DDTHH:MM:SS.sssZ` (UTC, fixed width: text order is time order) | string; writes also take a number (epoch seconds), an `@std.datetime` value, or ISO text with an offset (normalized to UTC) |
| `sql.json` | `TEXT`, `CHECK (json_valid(x))` | a JSON value through @std.json; `sql.json_null` for JSON's null |
| `sql.blob` | `BLOB` | string (written as BLOB) |
| `sql.uuid` | `TEXT`, checked | string; `default = sql.uuid_v7` |
| `sql.enum(values)` | `TEXT`, `CHECK (x IN (…))` | string |
| `sql.ref(table_or_name)` | the referenced key's type, `REFERENCES` | its value |

Column options: `null` (the column takes NULL; otherwise NOT NULL when
the table's `nulls` is `"explicit"`, the default), `default` (a constant,
or `sql.now`, `sql.uuid_v7`: see Defaults), `unique`, `check` (SQL text,
compiled as a named constraint `<table>_<column>_check`), `index`,
`hidden`, `validate` (an `@std.schema`), `renamed_from` (for `diff`),
`on_delete`/`on_update` (`ref`: "cascade", "restrict", "set_null" (needs
`null = true`, checked at declaration), "no_action").

Table options shape the schema, so they belong to the table, never to
`open`: `indexes` (lists of columns, or `{columns, unique = true, where
= "…"}`), `primary` (a composite key), `checks` (named SQL texts),
`strict` (STRICT tables: true by default), `nulls` (`"explicit"`: NOT
NULL unless `null = true`, the default; `"implicit"`: NULL unless `null
= false`), `renamed_from`, `before_insert`, `before_update`.

Relations: `has_many(name, table, key)`, `belongs_to(name, table, key)`,
`has_one(name, table, key)`, `has_many(name, table, {through = t, from =
…, to = …})`. A relation named like a column raises. Tables referenced by
name are resolved by `sql.open` (an unknown name raises there).

### The DDL

`db:ddl(table)` gives the statements the database's dialect would run to
create a table (`CREATE TABLE`, then its indexes), the way `q:sql()`
shows a query: columns in a fixed order (the primary key first, then by
name), every constraint named (`<table>_<column>_check`,
`<table>_<column>_enum`, `<table>_<column>_boolean`, `<table>_<column>_json`,
`<table>_<column>_uuid`, `<table>_<column>_time` for the fixed time
format; a table's `checks` are `<table>_check_<name>`), indexes named `<table>_<columns>_index`. `sync` and `diff` run
and write these.

### Defaults

A constant default goes into the DDL (`DEFAULT 'reader'`) and is filled
by the database. `sql.now` and `sql.uuid_v7` are filled by @std.sql in
Lua when a write omits the column (and `sql.now` is also the DDL default
`strftime('%Y-%m-%dT%H:%M:%fZ', 'now')`, which has the same fixed width);
a column added later with such a default gets its rows through the
rebuild (SQLite's `ADD COLUMN` refuses a non-constant default). Table
defaults (json) are copied for each row. `sql.json_object()` and
`sql.json_array()` are the empty JSON values (an empty Lua table would be
`{}`).

### Row types

Every function that returns rows is annotated with generics, so LuaLS
gives a row's type when the table carries a row class: `db:find(users,
1)` is a `User`, `db:all(users:where{…}:order("-id"))` a `User[]`, along
any chain of query methods (`first`, `upsert` and `insert` too). A
program declares that class once per table (`---@class User` with its
fields, then `---@type std.sql.Table<User>` on the table): the module
cannot derive it from the columns, which LuaLS's type system cannot map.
The type travels in a field that exists only for LuaLS (`__row`): LuaLS
3.15 does not substitute a generic class's parameter in its methods, but
it captures one from a field. `select` and `with` keep the row class (a
program that selects fewer columns or loads relations declares the
fields it reads). Checked with lua-language-server by hand
(`tests/std/sql_data/luals.sh` over `row_types.lua`), not a test gate.

### Opening

```lua
local db = assert(sql.open("sqlite:app.db", {schema = {users, posts}}))
local mem = assert(sql.open("sqlite::memory:", {schema = {users}}))
local raw = assert(sql.open("sqlite:legacy.db", {schema = {…}, plain = true}))
sql.open(url, {schema = {…}, protect = {require_where = false}, log = true, pool = 4,
               driver = {busy_timeout = 10}})
```

The URL is `<scheme>:<rest>`, split at the first `:`; `sqlite:` takes
the rest as a path as is (`sqlite::memory:` for memory). `sql.use(driver)`
adds a scheme. Options: `schema`, `plain`, `protect`, `log`, `pool`
(reading connections, 4 by default; the writer is one more), `driver`
(the driver's own options: @std.sqlite's for SQLite).

A memory database is one connection (each SQLite `:memory:` connection
is a separate database): `pool` is 0 and reads share the writer's turn.

### Protections

Runtime behavior only (what shapes the schema is the table's):

| Protection | Default | `plain = true` |
|---|---|---|
| `require_where`: `update`/`delete` need a condition (or `:all_rows()`) | on | off |
| `foreign_keys` | on | off |
| `explain`: errors that explain (below) | on | the driver's message as it is |
| `hidden`: hidden columns refused in conditions and orders | on | off |

### Queries: values that `db` runs

```lua
local q = users:where{role = "writer", ["age >="] = 18}:order"-created_at":limit(20)
local writers = assert(db:all(q))
local ana = db:first(users:where{email = "ana@x.org"})      -- a row, nil, or nil, err
local u = db:find(users, 1)
db:count(posts:where{published = true})
db:exists(users:where{email = "ana@x.org"})
print(q:sql())   --> SELECT "id", "email", … FROM "users" WHERE "role" = ? AND "age" >= ? ORDER BY "created_at" DESC LIMIT 20   {"writer", 18}
```

Conditions (keys and orders are code, never input: below):

```lua
users:where{
    role = "writer",                 -- =   (["role !="]: <>, which excludes NULLs as SQL does)
    ["age >="] = 18,                 -- >, <, <=
    ["name like"] = "An%",           -- also "not like"; LIKE escapes with \ (sql.like_escape(s))
    ["name contains"] = input,       -- also "starts with", "ends with": the input escaped
    ["id in"] = {1, 2, 3},           -- also "not in"
    ["age between"] = {18, 65},
    deleted_at = sql.null,           -- IS NULL; ["deleted_at !="] = sql.null: IS NOT NULL
}
users:where{role = "admin"}:or_where{["age >="] = 65}
users:where("lower(email) = lower(?)", input)
```

- `where{}` with no condition raises: a Lua table cannot hold `nil`, so
  `where{id = input.id}` with `input.id == nil` would otherwise be "every
  row". A value that is `nil` cannot be written; NULL is `sql.null`.
- `in` takes a sequence without holes and without `sql.null` (both
  raise: `NOT IN` with a NULL matches nothing); an empty list compiles
  to false (`in`) or true (`not in`) in every dialect.
- `require_where` counts compiled conditions: `update`/`delete` with
  none raise unless `:all_rows()`.
- A query is immutable: each call returns a new one. `select(...)`
  (columns, or `sql.raw("count(*) AS n")`; rows of a query with raw
  expressions or `group` are returned as the database gives them,
  without column conversion), `order(...)` (`"-col"` descending, a list
  for several; a query without order has none: `first` orders by the
  primary key), `limit(n)`, `offset(n)`, `group(...)` (columns only),
  `having(sql, ...)` (with values), `with(...)`, `join(...)`,
  `left_join(...)`, `all_rows()`. `count` counts the rows without
  `limit`/`offset` unless `{page = true}`.
- An unknown column, operator or relation raises when the query is built,
  with a suggestion (`users: no column "emial" (did you mean "email"?)`).
  Keys, operators and orders are code: a program that filters by user
  input passes it through `sql.pick(input, {"role", "age >="})`, which
  keeps only those keys (and returns `nil, message, "invalid"` for
  others) instead of letting input reach `where` (a raise) or a hidden
  column.
- Identifiers are quoted by the dialect (`"` doubled inside, for SQLite
  and PostgreSQL); table and column names come from declarations.

### Relations, without N+1

```lua
local feed = db:all(posts:where{published = true}:with("author"):order"-created_at":limit(10))
print(feed[1].title, feed[1].author.name)
local ana = db:find(users:with{posts = posts:where{published = true}:order"-created_at"}, 1)
db:all(posts:join("author"):where{["author.role"] = "writer"})
```

- `with` loads each relation with one more query per level (`WHERE key
  IN (…)`, in batches of the connection's variable limit minus the
  query's own values); the keys it needs are added to `select` and are
  in the rows. `has_many` gives a list (empty when none) in the sub-query's
  order (by primary key without one), `belongs_to`/`has_one` a row or nil
  (`has_one` with several matches: the first by primary key); a NULL
  foreign key gives nil without a query. `through`: the joining table's
  key is carried under a private alias, stripped, and children are
  de-duplicated per parent.
- `limit`/`offset` in a `with` sub-query are per parent (compiled with
  `ROW_NUMBER() OVER (PARTITION BY …)`).
- `join(relation)` filters: a `belongs_to`/`has_one` is an INNER JOIN, a
  `has_many`/`through` an `EXISTS (…)` (rows are never repeated);
  `left_join` keeps rows without a match, and conditions on its columns
  go into its `ON`. Rows are the main table's.
- Grouping children by keys relies on @std.int64 values being interned
  (one userdata per value), which holds while a load runs.

### Writing

```lua
local user = assert(db:insert(users, {email = "ana@x.org", name = "Ana"}))   -- the row as stored (hidden columns left out)
local more = assert(db:insert(users, {{email = "b@x.org", name = "Bea"}, {email = "c@x.org", name = "Cris"}}))
local n = assert(db:update(users:where{id = 1}, {name = "Ana María", age = sql.null}))
db:update(accounts:where{id = 2}, {["balance +"] = 100})                      -- also "-"
db:upsert(users, {email = "ana@x.org", name = "Ana"}, {on = "email"})        -- the row
db:delete(posts:where{published = false})
db:delete(posts:all_rows())
```

- Writes check columns (unknown ones raise), copy the input, run the
  hook on the copy (`before_insert(row)`; `before_update(changes)` gets
  only the changed columns), fill `sql.now`/`sql.uuid_v7`, validate the
  given columns (`validate`, types, enums; increments are numbers), then
  run. Validation failures are `nil, message, "invalid", "validate"`.
- `insert` returns the row as stored, read with `RETURNING`; a list runs
  one statement per row inside one transaction, so `more[i]` is input
  `i` (multi-row RETURNING has no order in SQLite).
- `upsert(table, row, {on = columns, update = columns})`: `on` names a
  unique key (a partial unique index's `where` is used), `update` the
  columns changed on conflict (by default the given ones but `on`); runs
  `before_insert`; returns the row (inserted or updated).
- `update` and `delete` return the count changed.

### Errors that explain

```lua
local _, err, code, detail = db:insert(users, {email = "ana@x.org", name = "Ana"})
-- users.email must be unique: a row with this value exists          constraint  unique
-- posts.author_id refers to users.id: no such row                   constraint  foreign_key
-- users.name is NOT NULL: give it a value, or declare it null = true constraint  not_null
-- users.age failed users_age_check (age >= 0)                       constraint  check
-- users.email: does not match the pattern ^[^@]+@[^@]+$             invalid     validate
```

- Messages name tables, columns and constraints, never values (they
  reach logs and HTTP clients). The offending values are a 5th value, a
  table (`{column = value}`, hidden columns left out) the program may
  show.
- Explanations are best effort from what the driver reports: SQLite
  names the columns of UNIQUE and NOT NULL failures and the name of a
  CHECK (hence named constraints); a FOREIGN KEY failure names nothing,
  so @std.sql checks the written row's references after the failure (one
  query per reference, in the same transaction) to name the column; a
  deferred failure at COMMIT is explained generically.
- `explain = false`: the driver's message as it is.

### Transactions and the pool

```lua
local ok, err = db:transaction(function(tx)
    local from = assert(tx:find(accounts, 1))
    if from.balance < 100 then tx:rollback("not enough money") end
    tx:update(accounts:where{id = 1}, {balance = from.balance - 100})
    tx:update(accounts:where{id = 2}, {["balance +"] = 100})
end)
db:transaction(fn, {read = true})       -- a read-only snapshot: no writer's turn
```

- `tx` has `db`'s reading and writing methods, raising on a failure (as
  @std.sqlite's: an error cannot be ignored and committed).
  `tx:rollback(message)` raises a private signal that `transaction`
  turns into a rollback and `nil, message`: nothing after it runs.
  Nested transactions are savepoints.
- **The writer's turn**: a database with one writer (SQLite) has one
  writer connection, outside `pool`. A write transaction, or a write
  outside one, waits for the turn (through @std.async when loaded, so
  other tasks run meanwhile; without it there is one task), then uses
  the writer connection; reads inside a write transaction use it too.
  The turn is one per database file within a Lua state (opening the same
  file twice shares it); `async.thread` states and other processes meet
  SQLite's lock (`busy_timeout`) as usual.
- Inside a transaction, the same task's calls on `db` (not `tx`) raise
  ("inside a transaction: use tx"): they would join it without raising,
  or wait for a turn the task holds.
- `{read = true}` transactions run on a reading connection with `PRAGMA
  query_only`: a write in them raises. Reads outside transactions use a
  free reading connection; when all are busy, a task waits (through
  @std.async; without it, `pool` connections cannot all be busy).
- A task cancelled while it holds a connection or the turn rolls back
  (@std.sqlite's transaction does) and releases both.

### Raw SQL and the plan

```lua
local rows = assert(db:sql_read("SELECT name, count(*) AS n FROM users JOIN posts ON posts.author_id = users.id "
    .. "WHERE posts.created_at > :since GROUP BY users.id", {since = "2026-01-01T00:00:00.000Z"}))
local r = assert(db:sql("UPDATE users SET role = ? WHERE id = ?", {"writer", 1}))   -- {changes, last_id}
print(db:explain(q))
```

`db:sql_read(text, values)` reads on a reading connection (`query_only`:
a write raises); `db:sql(text, values)` writes, with the writer's turn.
Values are always one table (positional array or named), so they never
mix with options. Rows are as the driver gives them. With `log = true`
their values are logged only with `log = {values = true}` (they have no
column to know what is hidden).

### Migrations

```lua
-- migrations/0002_add_role.lua
return {
    up = [[ALTER TABLE users ADD COLUMN role TEXT NOT NULL DEFAULT 'reader']],
    down = [[ALTER TABLE users DROP COLUMN role]],
}
```

```lua
local migrations = require("@std.embed").files("migrations/*.lua")
assert(db:migrate(migrations, {dir = "migrations"}))
db:migrate(migrations, {dir = "migrations", to = "0001_init"})
local status = db:migrations(migrations, {dir = "migrations"})   -- a report, never an error
```

- Files are named `NNNN_name.lua` (a zero-padded number; others raise)
  and run in number order. A migration returns `up` and `down`, each SQL
  text or a function of a transaction; a migration without `down` cannot
  be undone (`down` refuses with `"invalid"`). Functions cannot
  `require` (a built binary cannot see inside embedded text): helpers
  come in through `db:migrate(m, {env = {…}})`.
- `schema_migrations` (`name`, `checksum` (SHA-256 of the text with CRLF
  as LF), `at`) records what ran.
- **The lock and the transactions**: each migration is its own
  transaction, `BEGIN IMMEDIATE` (the database's write lock), which
  re-reads `schema_migrations` before running (another process may have
  run it), runs `up`, records it and commits; a failure rolls back that
  migration only and stops. Waiting for the lock uses `lock_timeout`
  (60 s by default), not the busy timeout. `foreign_keys = false` in a
  file runs it with foreign keys off: the pragma is set between
  transactions (it does nothing inside one), the transaction ends with
  `PRAGMA foreign_key_check` (a violation rolls back), and foreign keys
  come back on.
- Refusals (`"invalid"`, naming the file): an applied file whose checksum
  changed; an applied migration whose file is gone; a pending file
  numbered below an applied one (a merge) unless `{allow_gaps = true}`.
  `db:migrations` reports all of these instead.
- `down` undoes the last applied by number; `to = name` goes down to it
  (or up to it when it is pending).
- `migrations`: an @std.embed file system or any object with `list(dir)`
  and `read(path)`, or a plain table `{["0001_init.lua"] = text}` (no
  `dir`).

### `sync` and `diff`

```lua
db:sync()                                   -- prototypes: the database becomes the schema (what is additive)
db:sync({destructive = true})               -- also what loses data, through rebuilds
local text = db:diff("add_role")            -- a migration file's text, up and down
```

- They compare the **declared tables** with the database (introspection:
  `table_xinfo`, `index_list`, `foreign_key_list`, the stored DDL for
  checks, normalized by comparing it with the DDL @std.sql would generate
  for the stored definition). Tables not in the schema are left alone
  unless named in `drop = {…}`; `sqlite_*`, `schema_migrations`, virtual
  tables and their shadow tables, views and triggers are never dropped.
  `sync` twice is a no-op.
- `renamed_from` on a table or column turns drop + add into a rename.
- Additive changes (a table, a column SQLite can add, an index) are
  statements. Everything else is SQLite's 12-step rebuild
  (https://sqlite.org/lang_altertable.html#otheralter): foreign keys off;
  a transaction; the views and triggers that refer to the table saved and
  dropped; the new table created; rows copied for the kept columns
  (generated columns excluded; changed columns through `using = "expr"`,
  added NOT NULL columns through `fill = value`), `sqlite_sequence`
  carried for AUTOINCREMENT; the old table dropped and the new one
  renamed; indexes, triggers and views recreated (one that refers to a
  dropped column fails the rebuild, naming it); `PRAGMA
  foreign_key_check`; commit; foreign keys on.
- Destructive means data may be lost: a dropped table or column, a type
  change, NULL to NOT NULL without `fill`, a STRICT conversion over data
  that does not fit. `sync` without `destructive` lists them and does
  nothing about them; `diff` writes them marked `-- DESTRUCTIVE: …`;
  their results name what is lost.
- The driver's `rebuild(conn, plan)` does it for other databases (plan:
  `{table, columns = {{name, from, using, fill}…}, drop_columns, ddl}`).

### The CLI command

```lua
app:add(sql.command{open = function() return sql.open("sqlite:app.db", {schema = schema}) end,
                    migrations = migrations, dir = "migrations"})
```

```sh
notes db status            # migrations, pending, and refusals
notes db up                # apply the pending ones
notes db down [n] [--yes]  # undo the last n (asks unless --yes)
notes db new add_role      # write <dir>/NNNN_add_role.lua, empty
notes db diff add_role     # write <dir>/NNNN_add_role.lua from the schema (needs every migration applied)
```

`new` and `diff` write into `dir` relative to the current directory
(the source tree), numbered after the highest of the embedded and the
on-disk files.

### Logging

`log = true` logs each statement through @std.log (`sql` logger, debug):
the SQL, its values tagged by column (hidden ones as `"<hidden>"`), the
time, the rows; errors at warn without values.

## The driver contract

```lua
sql.use(sql.driver({
    name = "postgres",                 -- the URL scheme
    open = function(url, opts) return conn end,
    dialect = {
        quote = function(name) return '"' .. name:gsub('"', '""') .. '"' end,   -- must escape
        placeholder = function(i) return "$" .. i end,
        types = {id = "BIGSERIAL PRIMARY KEY", integer = "BIGINT", …},
        convert = {time = {read = …, write = …}, boolean = {…}, blob = {…}},  -- values per type
        returning = true,              -- INSERT … RETURNING (false: re-read by key; MySQL: last_id)
        upsert = function(table, columns, on, update) return sql_text end,
        limit = function(limit, offset) return sql_text end,
        like_case = "insensitive",     -- what LIKE does with case
        single_writer = false,         -- SQLite: true (the writer's turn)
        transactional_ddl = true,      -- MySQL: false (a migration is not atomic: said in status)
        max_variables = function(conn) return n end,
        introspect = function(conn, tables) return description end,   -- the shape is in this spec's appendix
        rebuild = function(conn, plan) end,
        explain = function(conn, err) return {kind, table, columns, constraint} end,
    },
}))
```

A connection has `run(sql, values)` → `{changes, last_id}`, `all(sql,
values)` → rows, `exec(script)`, `transaction(fn, opts)` (savepoints when
nested; `read = true`), `readonly(sql)` → whether a statement only reads,
`ok()` → whether it is usable (else the pool reopens it), `close()`;
errors are `nil, message, code, detail` with @std.sqlite's codes. The
SQLite driver (`@std.sql.internal.sqlite`) is the reference.

### Appendix: introspection's description

`{tables = {[table] = {columns = {{name, type, null, default (SQL text),
primary, generated}…}, indexes = {{name, columns, unique, origin, sql}…},
foreign_keys = {{columns, table, to, on_delete, on_update}…}, checks =
{{name, sql}…}, strict, autoincrement, ddl}}, objects = {{kind ("view" or
"trigger"), name, table, sql}…}}` (objects in creation order).

## Behavior notes

- Nothing touches the database before `db:…` gets a query; building a
  query is pure and cheap.
- Rows are plain tables (no methods, no lazy loading); a relation not
  asked for with `with` is absent.
- Values are converted by column type both ways; a value that does not
  fit its column is `"invalid"` before the database sees it. Reading a
  stored value that does not fit (a legacy database: a boolean column
  holding 2, a time without the fixed format) gives the raw value: reads
  never fail on data.
- Comparing values from rows: an int64 (past 2^53) cannot be compared
  with a number in Lua 5.1 (`x < 100` raises); money and counters that
  may grow are compared with `int64` methods.

## Commands

```
sh tests/run.sh std:sql              # the tests, also as a binary
sh tests/run.sh cross:sql            # arm64 and rv64 under qemu
sh tests/std/sql_data/luals.sh       # lua-language-server on the row types (by hand; a host tool)
```

## Project structure

```
src/std/sql/sql.lua                  @std.sql: tables, open, db, transactions, use/driver, command
src/std/sql/internal/{schema,query,compile,values,pool,errors,migrate,diff,command,sqlite}.lua
tests/std/sql_test.lua               the tests
tests/std/sql_data/                  migrations used by the tests, the LuaLS check
```

## Code style

As the other Lua modules of @std: one local table per file, LuaLS
annotations (generics where LuaLS can follow them) and an example on
every public function; `nil, message, code, detail` for expected
failures; raises for programming errors with the caller's position.

## Testing strategy

`tests/std/sql_test.lua`, on memory databases and temporary files:
- schema: every column type both ways (times from text with offsets,
  epoch and datetime, the fixed format and its order; json values and
  `json_null`; booleans; enums; uuid v7); defaults (DDL, Lua-filled,
  copied tables); hidden columns; DDL per table option; `ref` by name,
  self references, `set_null` without `null` raising;
- queries: every operator, `where{}` raising, holes and NULL in `in`,
  empty `in`, LIKE escaping and `contains`, AND/OR groups, fragments,
  order/limit/offset/group/having/raw select, `count` with pages, `q:sql()`,
  unknown names with suggestions, `sql.pick`, hidden columns refused;
- relations: every kind, nested, per-parent limits, query counts (no
  N+1), batches past the variable limit (also under `untrusted`), NULL
  keys, int64 keys, `join` without repeated rows, `left_join`;
- writes: insert one and many (order kept), update with increments and
  `sql.null`, upsert (update columns, partial index), delete,
  `require_where`, hooks on copies, validation, every explained error
  (no values in messages, the 5th value);
- transactions and the pool: commit, rollback, `tx:rollback` ends `fn`,
  nested, a failed call never committed, `db:` inside a transaction
  raising, read transactions refusing writes, two tasks writing at once
  never `busy`, reads while a write waits, the same file opened twice
  sharing the turn, a memory database on one connection, a cancelled
  task releasing its turn;
- migrations: up, down, `to` both ways, status reports, changed and
  missing files, gaps, a migration failing in the middle (the earlier
  ones stay), foreign keys off, two processes (a child process) where
  the second finds the work done, `env` for helpers, plain tables;
- `sync`/`diff`: additive changes; every destructive change through the
  rebuild (data of kept columns kept, `fill`, `using`, AUTOINCREMENT,
  views and triggers back, foreign keys checked); renames; untouched
  undeclared tables and internals; `sync` twice a no-op; `diff`'s text
  applied gives the schema;
- the command (`App:test`), logging (hidden values and `sql_read` values
  redacted), `explain`, `sql`/`sql_read`.
Runs as a binary on the three targets.

## Boundaries

- Always: values bound; protections on by default; queries pure until
  `db` runs them; migrations inside the program; a destructive change only
  when asked (`destructive = true`, a reviewed `diff`); values out of
  error messages.
- Ask first: drivers for other databases in @std (decision 18), codegen,
  Active Record or lazy loading (decision 21).
- Never: SQL with concatenated values or unescaped identifiers; a write
  that bypasses the writer's turn; dropping data without `destructive` or
  a reviewed migration; dropping tables the schema does not declare.

## Success criteria

1. The design session's examples (schema, queries, relations, writes,
   transactions, migrations, command) run as written (with the changes
   above).
2. No query loads relations with more than one query per relation level.
3. Two tasks of one Lua state writing to one database never see `busy`.
4. `diff` + `migrate` and `sync{destructive = true}` turn a database made
   from an older schema into the new one, keeping the data of the
   columns that remain; `sync` twice is a no-op.

## Decisions

1. The design session's choices (map decisions 15–21): layers as Go's,
   protections on with `plain`/`protect`, chained queries, SQLite only
   in @std, ISO 8601 UTC dates, migrations inside the program, nothing
   of codegen/Active Record/lazy loading.
2. A pool with one writer at a time (the user's choice): within a Lua
   state, writers wait for their turn through @std.async, never for
   SQLite's lock.
3. Times are ISO 8601 text in Lua, fixed width (the user's choice; the
   width so text order is time order).
4. The whole first version, `sync` and `diff` with destructive changes
   through SQLite's 12-step rebuild (the user's choice).
5. Error codes are @std.sqlite's (`constraint` with a kind as detail,
   `invalid` with `validate`): no new codes; values go in a 5th value,
   never in messages.
6. Row types (the user's choice after LuaLS 3.15 was checked: it keeps a
   row type when a table is passed directly, loses it along a chain):
   generic annotations everywhere, and row classes declared by the
   program (`---@class User`, `---@type std.sql.Table<User>`), documented;
   no promise about chains.
7. An adversarial review of the first draft found: `where{x = nil}`
   meaning every row; `:memory:` pools as separate databases; a
   migration lock that contradicted per-migration transactions and
   foreign keys off; `sync{destructive}` dropping undeclared and
   internal tables; time text that did not sort; LuaLS claims it cannot
   meet; per-parent limits in `with`; multi-row RETURNING order;
   `tx:rollback` without `return` committing; `db:` inside a transaction;
   pool deadlocks; read transactions that could write; values (PII) in
   error messages and logs; protections that shaped DDL from `open`;
   renames as drop + add; missing rebuild steps; `require` in embedded
   migrations; options colliding with named values; and many smaller
   gaps. This version answers each as described above.

8. An adversarial review of the code found: update and delete that
   dropped joins, limits and orders (they now filter by a key IN
   subquery); `sql_read` running BEGIN or a setting PRAGMA (refused);
   read transactions that could write on one connection (query_only
   around them); two `db`s of one file in one task meeting busy (an
   error now); a hang when @std.async loads inside a transaction (the
   main code is one owner, `async._main`); limits in a belongs_to `with`,
   left joins of has_many/has_one and groups in `with` (they raise; a
   join on has_one is an EXISTS, so rows never repeat); column and table
   checks of one name (table checks are `<table>_check_<name>`); foreign
   keys ignoring the protection; invalid dates, offsets, leap seconds
   and non-finite times taken; JSON null read as @std.json's; upsert
   overwriting columns not given; increments on text; `?` inside
   literals counted as values; SQLite's own text in dialect-neutral code
   (now the dialect's: `now_default`, `like_escape`, `explain`, `limit`,
   `checks`, `read_only_sql`, `read_write_sql`, `foreign_keys`,
   `foreign_key_check`). Each has a test ("review") that failed before
   its fix. Left as it is: a Lua table cannot hold `nil`, so
   `where{a = x, b = nil_value}` is `where{a = x}`: only an empty `where{}`
   is caught; programs check their inputs (`sql.pick`).

## Open questions

- None.
9. `sync` and `diff` (T9): the comparison is structural (columns' type,
   NULL, default without its parentheses and key position; the sets of
   unique columns, foreign keys and named checks; STRICT; AUTOINCREMENT;
   a JSON default by the value its literal holds, as @std.json writes an
   object's keys in no fixed order), never the stored text, which `ADD COLUMN` and renames rewrite. Indexes
   named `<table>_…_index` (also under `renamed_from`) belong to the
   schema: changed ones are recreated, undeclared ones dropped; other
   indexes are the program's and survive rebuilds. A column is added
   with `ADD COLUMN` only when that gives it exactly (no key, unique,
   check, `fill`, `using` or non-constant default; nullable or with a
   default); otherwise the table is rebuilt. A rebuild that loses
   nothing (a new check, STRICT, a type changed through `using`) runs
   without `destructive`: data that does not fit fails the copy, it is
   not dropped. Renames are applied first and the database described
   again, so the rest compares names as they will be; `diff` does the
   same inside a transaction it rolls back. Views are checked after a
   rebuild with `SELECT * FROM view LIMIT 0` (SQLite takes a broken view
   at CREATE), so the failure names the view; dependents are the views
   and triggers that name the table, transitively. `sync` runs in one
   transaction (all or nothing). `diff` with nothing to do returns nil,
   message, `"invalid"`; its `down` rebuilds back into the stored DDL.
   The planner writes SQLite's statements; the description is the
   driver's `introspect` (the appendix: `{tables = {[name] = …},
   objects = {{kind, name, table, sql}…}}`), and a driver without it
   cannot `sync`.
10. The command and logging (T10): `sql.command` requires @std.cli only
    when called (`@std.sql.internal.command`). `status` exits 1 when a
    migration has a problem; `diff` refuses until every migration is
    applied and prints the database's answer when nothing differs (exit
    0, no file); `down` asks through `cli.prompt.confirm` unless
    `--yes`, and a missing answer is an error. A log record's fields are
    `sql`, `ms`, `rows` (rows read, or changed), `values` (by position;
    `"<hidden>"` for a hidden column's) and `columns` (`table.column`
    per position, `?` for values the program bound itself); the column
    of each value travels beside the values table (`compile.tags`, weak
    keys), so drivers see the same values as before. Failures, including
    a statement that does not compile, are `warn` with `error` and
    `code`, never values.
11. Row types (the final checkpoint's LuaLS check): a generic class's
    parameter is not substituted in its methods by LuaLS 3.15, so
    `std.sql.Table<Row>` and `std.sql.Query<Row>` carry it in a field
    (`{ __row: Row }`) and every method takes `self` as `{__row: Row}`.
    A table's query methods are functions of `schema.lua` (they require
    the query module when called), so LuaLS knows them; the chain keeps
    the type, which the draft expected to lose.

