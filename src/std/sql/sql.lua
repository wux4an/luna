-- Declares tables in Lua and queries them without writing SQL: chained queries
-- that touch the database only when a database runs them, relations loaded
-- without one query per row, one writer at a time, and migrations inside the
-- program. Any database works through a driver; SQLite is included.
--
-- [`table`] declares a table and its columns, and [`open`] opens a database with
-- that schema. The methods of the database run the queries: [`all`], [`first`],
-- [`insert`], [`update`], [`delete`] and [`transaction`]. A failure is returned as
-- `nil, message, code, detail`; a wrong declaration or argument raises.
--
-- # Examples
--
-- ```lua
-- local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}})
-- local db = assert(sql.open("sqlite::memory:", {schema = {users}}))
-- assert(db:sync())
-- local ana = assert(db:insert(users, {email = "ana@x.org"}))
-- ana.email --> "ana@x.org"
-- db:close()
-- ```
--
-- # Topics
--
-- ## Declaring tables
-- - [`table`]
-- - [`id`]
-- - [`integer`]
-- - [`number`]
-- - [`text`]
-- - [`boolean`]
-- - [`time`]
-- - [`json`]
-- - [`blob`]
-- - [`uuid`]
-- - [`enum`]
-- - [`ref`]
--
-- ## Defaults and markers
-- - [`now`]
-- - [`uuid_v7`]
-- - [`null`]
-- - [`json_null`]
-- - [`json_object`]
-- - [`json_array`]
--
-- ## Queries and input
-- - [`raw`]
-- - [`like_escape`]
-- - [`pick`]
--
-- ## Opening and drivers
-- - [`open`]
-- - [`driver`]
-- - [`use`]
-- - [`command`]

-- Developer notes: a Lua layer over internal/ (schema, query, compile, pool, migrate,
-- diff) and the SQLite driver (internals/specs/std-sql.md).

local compile = require("@std.sql.internal.compile")
local diff = require("@std.sql.internal.diff")
local errors = require("@std.sql.internal.errors")
local migrate = require("@std.sql.internal.migrate")
local pool = require("@std.sql.internal.pool")
local query = require("@std.sql.internal.query")
local schema = require("@std.sql.internal.schema")
local sqlite_driver = require("@std.sql.internal.sqlite")
local values = require("@std.sql.internal.values")
require("@std.int64") -- keys and integers past 2^53

-- Conditions convert their values by column; a value that cannot be one
-- is a programming error there.
---@diagnostic disable-next-line: duplicate-set-field
compile.convert = function(t, name, v) -- replaces compile's default (internal/compile.lua)
  local out, err = values.to_db(t, name, v)
  if err then error("sql: where: " .. err, 6) end
  return out
end

---@class std.sql
local sql = {}

-- Tables ------------------------------------------------------------------------------

--- Declares a table: its columns, by name, and its options. Returns the table, which
--- queries and writes take.
---
--- The options are `indexes`, `primary`, `checks`, `strict`, `nulls`, `renamed_from`,
--- `before_insert` and `before_update`. Relations come from `has_many`, `belongs_to`
--- and `has_one`.
---
--- # Examples
---
--- ```lua
--- local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}})
--- users.name --> "users"
--- ```
---
--- # Raises
---
--- Raises if the declaration is wrong: a column that is not a column, or an unknown option.
---@type fun(name: string, columns: table<string, any>, opts?: table): std.sql.Table
sql.table = schema.table

--- An `INTEGER PRIMARY KEY` column. With `{autoincrement = true}`, ids are never reused.
---@type fun(opts?: table): integer
sql.id = schema.id
--- An integer column. Values past 2^53 come back as an `int64` (from [`@std.int64`]).
---@type fun(opts?: table): integer
sql.integer = schema.integer
--- A REAL column.
---@type fun(opts?: table): number
sql.number = schema.number
--- A TEXT column.
---@type fun(opts?: table): string
sql.text = schema.text
--- A boolean column, stored as 0 or 1.
---@type fun(opts?: table): boolean
sql.boolean = schema.boolean
--- A time column: ISO 8601 UTC text of a fixed width, such as `2026-10-13T14:00:00.000Z`.
---@type fun(opts?: table): string
sql.time = schema.time
--- A JSON column, stored as text. Its value is any Lua value that JSON can hold.
---@type fun(opts?: table): any
sql.json = schema.json
--- A BLOB column: bytes, stored as they are.
---@type fun(opts?: table): string
sql.blob = schema.blob
--- A UUID column, stored as text.
---@type fun(opts?: table): string
sql.uuid = schema.uuid
--- A TEXT column that holds one of `values`, a list of strings.
---@type fun(values: string[], opts?: table): string
sql.enum = schema.enum
--- A reference to another table's key: the table itself, or its name, which [`open`]
--- resolves. Names serve for a table that refers to itself, or for two that refer to
--- each other.
---@type fun(target: std.sql.Table|string, opts?: table): any
sql.ref = schema.ref

--- A default: the time of the write.
---@type table
sql.now = schema.now
--- A default: a new UUID, version 7.
---@type table
sql.uuid_v7 = schema.uuid_v7
--- NULL, in conditions and in writes. A Lua table cannot hold `nil`, so this value stands for it.
---@type table
sql.null = schema.null
--- JSON's `null` in a JSON column. SQL NULL is [`null`].
---@type table
sql.json_null = schema.json_null

--- Raw SQL, written into a select list as it is: `users:select("role", sql.raw("count(*) AS n"))`.
---@type fun(text: string)
sql.raw = query.raw

--- Escapes the wildcards of LIKE in `s`: `%`, `_` and `\`. Use it for the parts of a
--- `like` pattern that come from the user.
---@type fun(s: string): string
sql.like_escape = query.like_escape

--- Keeps the keys of `input` that `allowed` lists, in a new table. Keys, operators and
--- orders are code, so input passes through here before a query uses it.
---
--- # Examples
---
--- ```lua
--- local cond = assert(sql.pick({role = "writer", admin = true}, {"role"}))
--- cond.role --> "writer"
--- cond.admin --> nil
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `input` holds a key that `allowed` does not list:
---
--- - `invalid`: a key is not allowed. The message names the keys.
---
--- ```lua
--- local cond, message, code = sql.pick({admin = true}, {"role"})
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `input` is not a table, or if `allowed` is not a list.
---@type fun(input: table, allowed: string[]): table?, string?, string?
sql.pick = query.pick

--- An empty JSON object, for a default. A Lua `{}` would be ambiguous: it is an empty
--- array as well.
---
--- # Examples
---
--- ```lua
--- local settings = sql.json{default = sql.json_object()}
--- type(sql.json_object()) --> "table"
--- ```
---@return table object the empty JSON object
function sql.json_object() return schema.JSON_OBJECT end

--- An empty JSON array, for a default.
---
--- # Examples
---
--- ```lua
--- local tags = sql.json{default = sql.json_array()}
--- type(sql.json_array()) --> "table"
--- ```
---@return table array the empty JSON array
function sql.json_array() return schema.JSON_ARRAY end

local function bad(func, message, level)
  error(("bad argument to 'sql.%s' (%s)"):format(func, message), (level or 2) + 1)
end

-- Drivers -----------------------------------------------------------------------------

local drivers = {}

local DIALECT_REQUIRED = { "quote", "placeholder", "types" }
local DIALECT_DEFAULTS = {
  returning = false,
  single_writer = false,
  transactional_ddl = true,
  like_case = "sensitive",
  strict_suffix = "",
}

--- Makes a driver for [`use`]: the URL scheme it serves, how to open a connection, and
--- its dialect (how SQL is written for it).
---
--- `def.name` is the URL scheme. `def.open(rest, opts)` gives a connection with the
--- methods `run`, `all`, `exec`, `readonly`, `transaction`, `ok` and `close`. `def.dialect`
--- has `quote`, `placeholder` and `types`, and may have `returning`, `upsert`, `limit`,
--- `convert`, `like_case`, `single_writer`, `transactional_ddl`, `max_variables`,
--- `introspect`, `rebuild` and `explain`. SQLite's driver is built in.
---
--- # Examples
---
--- ```lua no-run
--- # local open ---@type any
--- # local dialect ---@type any
--- sql.use(sql.driver({name = "postgres", open = open, dialect = dialect}))
--- ```
---
--- # Raises
---
--- Raises if a required part of `def` is missing.
---@param def table the driver's name, `open` and `dialect`
---@return table driver the driver, for [`use`]
function sql.driver(def)
  if type(def) ~= "table" then bad("driver", "a table expected") end
  if type(def.name) ~= "string" or not def.name:match("^[%a][%w+.-]*$") then
    bad("driver", "name: a URL scheme expected")
  end
  if type(def.open) ~= "function" then bad("driver", "open: a function expected") end
  if type(def.dialect) ~= "table" then bad("driver", "dialect: a table expected") end
  local dialect = {}
  for key, value in pairs(def.dialect) do dialect[key] = value end
  for _, key in ipairs(DIALECT_REQUIRED) do
    if dialect[key] == nil then bad("driver", "dialect." .. key .. " is required") end
  end
  for key, value in pairs(DIALECT_DEFAULTS) do
    if dialect[key] == nil then dialect[key] = value end
  end
  return { name = def.name, open = def.open, dialect = dialect, _driver = true }
end

--- Adds a driver, so that [`open`] opens the URLs of its scheme.
---
--- # Examples
---
--- ```lua no-run
--- sql.use(require("luna-postgres"))
--- ```
---
--- # Raises
---
--- Raises if `driver` is not a value of [`driver`].
---@param driver table a value of [`driver`]
function sql.use(driver)
  if type(driver) ~= "table" or not driver._driver then bad("use", "a driver (sql.driver) expected") end
  drivers[driver.name] = driver
end

sql.use(sql.driver(sqlite_driver))

-- Databases ---------------------------------------------------------------------------

--- A database opened by [`open`]: its methods run queries, writes, transactions and
--- migrations.
---
--- # Examples
---
--- ```lua
--- local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}})
--- local db = assert(sql.open("sqlite::memory:", {schema = {users}}))
--- assert(db:sync())
--- db:count(users) --> 0
--- db:close()
--- ```
---
--- # Notes
---
--- - Writes take the writer's turn: one at a time for each database.
---@class std.sql.db
---@field package driver table
---@field package writer table
---@field package opts table
---@field package tables table<string, std.sql.Table>
---@field package readers table[]
---@field package pool_size integer
---@field package turn table the writer's turn (internal/pool.lua)
---@field package in_tx table<thread, true>
---@field package protect table
---@field package closed boolean? true once `close` has run
local Db = {}
Db.__index = Db

-- A view of a database inside a transaction: the same methods, on the
-- transaction's connection (`_conn`), over the database (`_base`).
local function view_of(base, conn, state)
  return setmetatable({ _base = base, _conn = conn, _state = state }, {
    __index = function(_, k)
      local m = Db[k]
      if m ~= nil then return m end
      return base[k]
    end,
  })
end

local function check(self, func)
  local base = rawget(self, "_base") or self
  if getmetatable(base) ~= Db then error(("sql: %s: not a database"):format(func), 3) end
  if base.closed then error(("sql: %s: the database is closed"):format(func), 3) end
  if not rawget(self, "_base") and base.in_tx[pool.current()] then
    error(("sql: %s: inside a transaction: use tx"):format(func), 3)
  end
end

local logged -- (Logging, below)

-- A reading connection free of read transactions (opened as needed, up
-- to `pool`); waits through @std.async when all are held.
local function reader(self)
  while true do
    for _, r in ipairs(self.readers) do
      if not r.held then return r end
    end
    if #self.readers < self.pool_size then
      local conn, message = self.driver.open(self.rest, self.opts.driver or {})
      if not conn then error("sql: a reading connection: " .. tostring(message), 0) end
      if self.opts.log then conn = logged(conn) end
      local only = self.driver.dialect.read_only_sql
      if only then assert(conn:exec(only)) end
      if not self.protect.foreign_keys and self.driver.dialect.foreign_keys then
        assert(conn:exec(self.driver.dialect.foreign_keys(false)))
      end
      local r = { conn = conn }
      self.readers[#self.readers + 1] = r
      return r
    end
    local async = package.loaded["@std.async"]
    if not async then error("sql: every reading connection is held by a read transaction", 0) end
    async.sleep(0.002)
  end
end

-- Runs fn(conn) on the connection a call gets: the transaction's inside
-- one; for a write, the writer under the turn; for a read, a reading
-- connection (the writer under the turn for a memory database).
---@return any ...
local function use(self, write, fn)
  local conn = rawget(self, "_conn")
  if conn then return fn(conn) end
  if not self.driver.dialect.single_writer then return fn(self.writer) end
  if write or self.pool_size == 0 then
    return pool.with_turn(self.turn, function() return fn(self.writer) end, self.writer)
  end
  return fn(reader(self).conn)
end

local function check_values(values, func)
  if values ~= nil and type(values) ~= "table" then
    error(("bad argument #2 to 'sql.%s' (values: a table expected, got %s)"):format(func, type(values)), 3)
  end
end

-- Pragmas that only read (others set something, also in the form
-- PRAGMA name(value)).
local READ_PRAGMAS = {}
for _, name in ipairs({ "application_id", "busy_timeout", "cache_size", "collation_list", "compile_options",
  "data_version", "database_list", "encoding", "foreign_key_check", "foreign_key_list",
  "foreign_keys", "freelist_count", "function_list", "index_info", "index_list", "index_xinfo",
  "integrity_check", "journal_mode", "module_list", "page_count", "page_size", "pragma_list",
  "quick_check", "schema_version", "synchronous", "table_info", "table_list", "table_xinfo",
  "trusted_schema", "user_version", "query_only" }) do
  READ_PRAGMAS[name] = true
end
-- The read pragmas whose argument names what to read (not a value to set).
local READ_WITH_ARGUMENT = {
  foreign_key_check = true,
  foreign_key_list = true,
  index_info = true,
  index_list = true,
  index_xinfo = true,
  integrity_check = true,
  quick_check = true,
  table_info = true,
  table_xinfo = true,
  table_list = true,
}

-- Whether SQL text begins a transaction, ends one, or changes a setting:
-- statements a driver may call read-only that a reading connection must
-- never run.
local function changes_connection(text)
  local body = text:gsub("^%s+", "")
  while true do
    local after = body:gsub("^%-%-[^\n]*\n?%s*", ""):gsub("^/%*.-%*/%s*", "")
    if after == body then break end
    body = after
  end
  local word = (body:match("^(%a+)") or ""):upper()
  if word == "BEGIN" or word == "COMMIT" or word == "END" or word == "ROLLBACK" or word == "SAVEPOINT"
    or word == "RELEASE" or word == "ATTACH" or word == "DETACH" or word == "VACUUM" then
    return true
  end
  if word == "PRAGMA" then
    local name, rest = body:match("^%a+%s+([%w_%.]+)%s*(.*)$")
    name = (name or ""):lower():gsub("^%w+%.", "")
    if not READ_PRAGMAS[name] then return true end
    if rest:match("^=") then return true end
    if rest:match("^%(") and not READ_WITH_ARGUMENT[name] then return true end
  end
  return false
end

--- Runs SQL that writes, with its values: `{changes, last_id}`.
---
--- The values are one table: an array for `?` placeholders, or a table of named values.
--- A statement that only reads raises: use [`sql_read`] for it.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- db:sql("UPDATE users SET role = ? WHERE id = ?", {"editor", 1}).changes --> 1
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail`:
---
--- - `invalid`: the statement is wrong, such as a table or column that does not exist.
--- - `constraint`: a unique, primary key, foreign key or NOT NULL constraint failed.
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- local r, message, code = db:sql("UPDATE users SET email = ? WHERE id = ?", {"bo@x.org", 1})
--- code --> "constraint"
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string, if `values` is not a table, or if the statement only reads.
---@param text string the statement, with `?` placeholders or `:name` names
---@param values? table the values: an array, or a table of named values
---@return {changes: number, last_id: any}|nil result `changes` and `last_id` of the statement
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:sql(text, values)
  check(self, "sql")
  if type(text) ~= "string" then bad("sql", "SQL text expected") end
  check_values(values, "sql")
  return use(self, true, function(conn)
    local only, message, code, detail = conn:readonly(text)
    if only == nil then return nil, message, code, detail end
    if only then error("sql: sql: the statement only reads: use db:sql_read", 4) end
    return conn:run(text, values)
  end)
end

--- Runs SQL that only reads, with its values: the rows, as the driver gives them.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- local rows = assert(db:sql_read("SELECT name FROM users WHERE age > ?", {18}))
--- rows[1].name --> "Ana"
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement fails:
---
--- - `invalid`: the statement is wrong, such as a table that does not exist.
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- local rows, message, code = db:sql_read("SELECT * FROM nowhere")
--- code --> "invalid"
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string, or if the statement writes.
---@param text string the statement, which only reads
---@param values? table the values: an array, or a table of named values
---@return table[]|nil rows the rows, as the driver gives them
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:sql_read(text, values)
  check(self, "sql_read")
  if type(text) ~= "string" then bad("sql_read", "SQL text expected") end
  check_values(values, "sql_read")
  if changes_connection(text) then
    error("sql: sql_read: the statement changes the connection (a transaction or a setting): not for sql_read", 2)
  end
  return use(self, false, function(conn)
    local only, message, code, detail = conn:readonly(text)
    if only == nil then return nil, message, code, detail end
    if not only then error("sql: sql_read: the statement writes: use db:sql", 4) end
    return conn:all(text, values)
  end)
end

---The SQL text and values of a query, in `db`'s dialect (SQLite's
---without one).
---
---```lua
---print(users:where{role = "writer"}:sql())
---```
---@param db? std.sql.db
---@return string text
---@return any[] values
local function query_sql(q, db)
  if q == nil then error("sql: sql: a query expected", 2) end
  if getmetatable(q) == schema.Table then q = query.new(q) end
  if db ~= nil and getmetatable(db) ~= Db then error("sql: sql: a database expected", 2) end
  local dialect = db and db.driver.dialect or sqlite_driver.dialect
  local protect = db and db.protect or { hidden = true }
  local text, vals = compile.select(q, dialect, { hidden = protect.hidden })
  vals.n = nil
  return text, vals
end
query.Query.sql = query_sql
schema.Table.sql = query_sql

-- Reading ----------------------------------------------------------------------------

local function as_query(x, func)
  if getmetatable(x) == schema.Table then return query.new(x) end
  if getmetatable(x) ~= query.Query then error(("sql: %s: a query or a table expected"):format(func), 3) end
  return x
end

local function check_query(self, q, func)
  if not self.tables[q.table.name] or self.tables[q.table.name] ~= q.table then
    error(("sql: %s: %s is not in this database's schema"):format(func, q.table.name), 3)
  end
end

local function compile_opts(self) return { hidden = self.protect.hidden } end

-- Runs a SELECT and converts its rows (unless they are raw: group or raw
-- columns).
local function read(conn, q, text, vals)
  local rows, message, code, detail = conn:all(text, vals)
  if not rows then return nil, message, code, detail end
  local raw = q.group_by
  for _, c in ipairs(q.columns or {}) do
    if getmetatable(c) == query.Raw then raw = true end
  end
  if not raw then
    for _, row in ipairs(rows) do values.from_db(q.table, row) end
  end
  return rows
end

-- Relations --------------------------------------------------------------------------

-- The distinct non-nil values of `rows[i][column]`, in order (int64 keys
-- are interned: equal values are one userdata).
local function distinct(rows, column)
  local seen, out = {}, {}
  for _, row in ipairs(rows) do
    local v = row[column]
    if v ~= nil and not seen[v] then
      seen[v] = true
      out[#out + 1] = v
    end
  end
  return out
end

-- The columns a query must select for its relations' keys.
local function with_keys(q)
  if not q.withs or not q.columns then return q end
  local need, have = {}, {}
  for _, c in ipairs(q.columns) do if type(c) == "string" then have[c] = true end end
  for name in pairs(q.withs) do
    local r = q.table.relations[name]
    if r.kind == "belongs_to" then need[#need + 1] = r.key else need[#need + 1] = q.table.primary[1] end
  end
  local cols = {}
  for _, c in ipairs(q.columns) do cols[#cols + 1] = c end
  for _, c in ipairs(need) do
    if not have[c] then
      cols[#cols + 1] = c
      have[c] = true
    end
  end
  local copy = setmetatable({}, query.Query)
  for k, v in pairs(q) do copy[k] = v end
  copy.columns = cols
  return copy
end

local load_relations

-- Rows of `sub` restricted to `keys` (in batches the variable limit
-- allows), through `opts` (carry, window); nested relations loaded.
local function fetch(self, conn, sub, column, keys, opts)
  local dialect = self.driver.dialect
  local _, own = compile.select(sub, dialect, compile_opts(self))
  local max = dialect.max_variables and dialect.max_variables(conn) or 999
  local size = math.max(1, max - own.n)
  local out = {}
  for start = 1, #keys, size do
    local batch = {}
    for i = start, math.min(#keys, start + size - 1) do batch[#batch + 1] = keys[i] end
    local o = { hidden = self.protect.hidden, window = opts.window }
    if opts.carry then
      o.carry = { through = opts.carry.through, from = opts.carry.from, to = opts.carry.to, keys = batch }
    else
      o.restrict = { column = column, keys = batch }
    end
    local text, vals = compile.select(sub, dialect, o)
    local rows, message, code, detail = read(conn, sub, text, vals)
    if not rows then return nil, message, code, detail end
    for _, row in ipairs(rows) do
      row.__sql_n = nil
      out[#out + 1] = row
    end
  end
  local ok, message, code, detail = load_relations(self, conn, sub, out)
  if not ok then return nil, message, code, detail end
  return out
end

-- Loads `q`'s relations (`with`) into `rows`: one query per relation
-- (and batch). true, or nil, message, code, detail.
load_relations = function(self, conn, q, rows)
  if not q.withs or #rows == 0 then return true end
  local names = {}
  for name in pairs(q.withs) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local spec = q.withs[name]
    local r = q.table.relations[name]
    local target = r.target
    local pk = target.primary[1]
    local sub = spec == true and query.new(target) or spec
    if sub.group_by then error(("sql: with: %s: a relation's query cannot group"):format(name), 0) end
    if r.kind == "belongs_to" then
      if sub.limit_n or sub.offset_n then
        error(("sql: with: %s is a belongs_to: one row per parent, no limit or offset"):format(name), 0)
      end
      local keys = distinct(rows, r.key)
      local found, message, code, detail = fetch(self, conn, with_keys(sub), pk, keys, {})
      if not found then return nil, message, code, detail end
      local by_key = {}
      for _, row in ipairs(found) do by_key[row[pk]] = row end
      for _, row in ipairs(rows) do
        local k = row[r.key]
        row[name] = k ~= nil and by_key[k] or nil
      end
    else
      local parent_pk = q.table.primary[1]
      local keys = distinct(rows, parent_pk)
      if not sub.orders then sub = sub:order(pk) end
      local group_key = r.through and "__sql_from" or r.key
      local opts = { window = (sub.limit_n or sub.offset_n) and { partition = r.key } or nil }
      if r.through then
        opts.carry = { through = r.through, from = r.from, to = r.to }
      elseif sub.columns then
        local has = false
        for _, c in ipairs(sub.columns) do if c == r.key then has = true end end
        if not has then sub = sub:select(r.key, unpack(sub.columns)) end
      end
      sub = with_keys(sub)
      local found, message, code, detail = fetch(self, conn, sub, r.key, keys, opts)
      if not found then return nil, message, code, detail end
      local groups = {}
      for _, child in ipairs(found) do
        local k = child[group_key]
        local list = groups[k]
        if not list then
          list = { seen = {} }
          groups[k] = list
        end
        local id = child[pk]
        if not (r.through and id ~= nil and list.seen[id]) then
          if id ~= nil then list.seen[id] = true end
          list[#list + 1] = child
        end
        child.__sql_from = nil
      end
      for _, row in ipairs(rows) do
        local list = groups[row[parent_pk]] or {}
        list.seen = nil
        if r.kind == "has_one" then row[name] = list[1] else row[name] = list end
      end
    end
  end
  return true
end

--- Returns the rows of a query, or every row of a table.
---
--- The rows are in the order of the query. A query without an order gives its rows in
--- the order the driver finds them.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- local writers = assert(db:all(users:where{role = "writer"}))
--- #writers --> 1
--- writers[1].name --> "Ana"
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the query fails, as [`sql_read`] does.
---
--- # Raises
---
--- Raises if `q` is not a query or a table of this database.
---@generic Row
---@param q {__row: Row} a query or a table
---@return Row[]|nil rows every row, in order
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:all(q)
  check(self, "all")
  q = as_query(q, "all")
  check_query(self, q, "all")
  q = with_keys(q)
  local text, vals = compile.select(q, self.driver.dialect, compile_opts(self))
  return use(self, false, function(conn)
    local rows, message, code, detail = read(conn, q, text, vals)
    if not rows then return nil, message, code, detail end
    local ok
    ok, message, code, detail = load_relations(self, conn, q, rows)
    if not ok then return nil, message, code, detail end
    return rows
  end)
end

--- Returns the first row of a query, or `nil` when there is none.
---
--- Without an order, the first row is the one with the smallest primary key.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- db:first(users:where{email = "ana@x.org"}).name --> "Ana"
--- db:first(users:where{email = "nobody@x.org"}) --> nil
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the query fails, as [`sql_read`] does.
---
--- # Raises
---
--- Raises if `q` is not a query or a table of this database.
---@generic Row
---@param q {__row: Row} a query or a table
---@return Row|nil row the first row, or nil when there is none
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:first(q)
  check(self, "first")
  q = as_query(q, "first")
  check_query(self, q, "first")
  if not q.orders and #q.table.primary > 0 then q = q:order(unpack(q.table.primary)) end
  q = with_keys(q:limit(1))
  local text, vals = compile.select(q, self.driver.dialect, compile_opts(self))
  return use(self, false, function(conn)
    local rows, message, code, detail = read(conn, q, text, vals)
    if not rows then return nil, message, code, detail end
    local ok
    ok, message, code, detail = load_relations(self, conn, q, rows)
    if not ok then return nil, message, code, detail end
    return rows[1]
  end)
end

--- Returns the row of a table, or of a query over it, whose primary key is `key`.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- db:find(users, 1).email --> "ana@x.org"
--- db:find(users, 99) --> nil
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the query fails, as [`sql_read`] does.
---
--- # Raises
---
--- Raises if `t` is not a table or query of this database.
---@generic Row
---@param t {__row: Row} a table or a query
---@param key any the primary key's value
---@return Row|nil row the row, or nil when there is none
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:find(t, key)
  check(self, "find")
  local q = as_query(t, "find")
  if key == nil then error("sql: find: a key expected (nil finds nothing)", 2) end
  local primary = q.table.primary
  if #primary ~= 1 then error(("sql: find: %s has no single-column key"):format(q.table.name), 2) end
  return self:first(q:where({ [primary[1]] = key }))
end

---The options of [`count`].
---@class std.sql.count_options
---@field page? boolean counts the rows of the page that `limit` and `offset` give (default `false`: they are not counted)

--- Returns how many rows a query has.
---
--- A query's `limit` and `offset` are not counted, unless `opts.page` is set: then the
--- count is of the rows of the page.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- db:count(users:where{role = "reader"}) --> 1
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the query fails, as [`sql_read`] does.
---
--- # Raises
---
--- Raises if `q` is not a query or a table of this database.
---@param q std.sql.Query|std.sql.Table a query, or a table
---@param opts? std.sql.count_options
---@return integer|nil count how many rows
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:count(q, opts)
  check(self, "count")
  q = as_query(q, "count")
  check_query(self, q, "count")
  local text, vals = compile.count(q, self.driver.dialect, compile_opts(self), opts and opts.page)
  return use(self, false, function(conn)
    local rows, message, code, detail = conn:all(text, vals)
    if not rows then return nil, message, code, detail end
    return rows[1].n
  end)
end

--- Returns whether a query has a row.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- db:exists(users:where{email = "ana@x.org"}) --> true
--- db:exists(users:where{email = "nobody@x.org"}) --> false
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the query fails, as [`sql_read`] does.
---
--- # Raises
---
--- Raises if `q` is not a query or a table of this database.
---@param q std.sql.Query|std.sql.Table a query, or a table
---@return boolean|nil found true when a row matches
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:exists(q)
  check(self, "exists")
  q = as_query(q, "exists")
  local row, message, code, detail = self:first(q)
  if row == nil and message then return nil, message, code, detail end
  return row ~= nil
end

--- Returns the database's plan for a query, as text.
---
--- The plan depends on the database: use it to see whether a query uses an index.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- type(db:explain(users:where{role = "writer"})) --> "string"
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the query cannot be planned, as [`sql_read`] does.
---
--- # Raises
---
--- Raises if `q` is not a query or a table of this database.
---@param q std.sql.Query|std.sql.Table a query, or a table
---@return string|nil plan the plan
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:explain(q)
  check(self, "explain")
  q = as_query(q, "explain")
  check_query(self, q, "explain")
  local text, vals = compile.select(q, self.driver.dialect, compile_opts(self))
  return use(self, false, function(conn)
    if not self.driver.dialect.explain then return nil, "sql.explain: this driver has no plan", "invalid" end
    local rows, message, code, detail = conn:all(self.driver.dialect.explain .. text, vals)
    if not rows then return nil, message, code, detail end
    local lines = {}
    for i, r in ipairs(rows) do lines[i] = tostring(r.detail) end
    return table.concat(lines, "\n")
  end)
end

-- Writing ----------------------------------------------------------------------------

local function check_table(self, t, func)
  if getmetatable(t) ~= schema.Table then error(("sql: %s: a table expected"):format(func), 3) end
  if self.tables[t.name] ~= t then error(("sql: %s: %s is not in this database's schema"):format(func, t.name), 3) end
end

-- A copy of `row` through the hook, with Lua-filled defaults, every
-- column validated and converted: the columns (sorted), their database
-- values and the Lua row; or nil, message, "invalid", "validate", values.
-- Unknown columns raise (at `level`).
---@return any cols, any values_or_message, any row_or_code, any detail, any values
local function prepare_row(self, t, row, hook, defaults, level)
  if type(row) ~= "table" then error("sql: a row (a table) expected", level + 1) end
  local copy = {}
  for k, v in pairs(row) do copy[k] = v end
  if hook then hook(copy) end
  for k in pairs(copy) do
    if type(k) ~= "string" or not t.columns[k] then
      query.check_column(t, tostring(k), level + 1)
    end
  end
  if defaults then
    for name, col in pairs(t.columns) do
      if copy[name] == nil then
        if col.opts.default == schema.now then
          copy[name] = values.format_time(require("@std.time").now())
        elseif col.opts.default == schema.uuid_v7 then
          copy[name] = require("@std.uuid").v7()
        end
      end
    end
  end
  local cols = {}
  for k in pairs(copy) do cols[#cols + 1] = k end
  table.sort(cols)
  local db_values = { n = #cols }
  for i, name in ipairs(cols) do
    local v = copy[name]
    local col = t.columns[name]
    if col.opts.validate and v ~= schema.null then
      local ok, err = col.opts.validate:validate(v)
      if ok == nil and err then
        return nil, ("%s.%s: %s"):format(t.name, name, err), "invalid", "validate",
          not col.opts.hidden and { [name] = v } or nil
      end
    end
    local out, err, is_null = values.to_db(t, name, v, self.driver.dialect.convert)
    if err then return nil, err, "invalid", "validate", not col.opts.hidden and { [name] = v } or nil end
    db_values[i] = (is_null and nil) or out
    compile.tag(db_values, i, t, name)
  end
  return cols, db_values, copy
end

local function returning_list(self, t)
  local q = self.driver.dialect.quote
  local out = {}
  for _, name in ipairs(t.column_order) do
    if not t.columns[name].opts.hidden then out[#out + 1] = q(name) end
  end
  return table.concat(out, ", ")
end

-- Runs a statement that returns rows; a failure (also one @std.sqlite's
-- transaction raises) comes back as nil, message, code, detail.
local function run_rows(conn, text, vals)
  local ok, rows, message, code, detail = pcall(conn.all, conn, text, vals)
  if not ok then
    if type(rows) == "table" and rows[1] then return nil, rows[1], rows[2], rows[3] end
    error(rows, 0)
  end
  return rows, message, code, detail
end

local function run_changes(conn, text, vals)
  local ok, r, message, code, detail = pcall(conn.run, conn, text, vals)
  if not ok then
    if type(r) == "table" and r[1] then return nil, r[1], r[2], r[3] end
    error(r, 0)
  end
  return r, message, code, detail
end

local function explained(self, conn, t, row, message, code, detail)
  if not self.protect.explain then return nil, message, code, detail end
  local m, c, d, v = errors.explain(t, row, message, code, detail, conn, self.driver.dialect)
  return nil, m, c, d, v
end

local function insert_one(self, conn, t, row)
  local cols, vals, copy, d, v = prepare_row(self, t, row, t.opts.before_insert, true, 4)
  if not cols then return nil, vals, copy, d, v end
  local q = self.driver.dialect.quote
  local text
  if #cols == 0 then
    text = ("INSERT INTO %s DEFAULT VALUES RETURNING %s"):format(q(t.name), returning_list(self, t))
  else
    local names, marks = {}, {}
    for i, c in ipairs(cols) do names[i], marks[i] = q(c), self.driver.dialect.placeholder(i) end
    text = ("INSERT INTO %s (%s) VALUES (%s) RETURNING %s"):format(q(t.name), table.concat(names, ", "),
      table.concat(marks, ", "), returning_list(self, t))
  end
  local rows, message, code, detail = run_rows(conn, text, vals)
  if not rows then return explained(self, conn, t, copy, message, code, detail) end
  return values.from_db(t, rows[1])
end

--- Inserts a row, or a list of rows in one transaction. Returns the row as it was stored,
--- without its hidden columns, or the list of stored rows.
---
--- Defaults fill the columns that the row does not give.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(accounts, {balance = 500})); assert(db:insert(accounts, {balance = 0}))
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- local cy = assert(db:insert(users, {email = "cy@x.org", name = "Cy"}))
--- cy.role --> "reader"
--- #assert(db:insert(users, {{email = "di@x.org"}, {email = "ed@x.org"}})) --> 2
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail, values`:
---
--- - `constraint`: a unique or NOT NULL constraint failed. The detail tells which, and
---   `values` holds the row.
--- - `validate`: a value does not fit its column, such as text for an integer column.
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(accounts, {balance = 500})); assert(db:insert(accounts, {balance = 0}))
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- local row, message, code = db:insert(users, {email = "ana@x.org"})
--- code --> "constraint"
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if `t` is not a table of this database, or if `row` is not a table.
---@generic Row
---@param t std.sql.Table|{__row: Row} the table to insert into
---@param row table the row, or a list of rows
---@return Row|Row[]|nil stored the row as stored, or the list of stored rows
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail the kind of the constraint, for `constraint`
---@return table? values the row that failed
function Db:insert(t, row)
  check(self, "insert")
  check_table(self, t, "insert")
  if type(row) ~= "table" then error("sql: insert: a row or a list of rows expected", 2) end
  if next(row) == nil then error("sql: insert: an empty row or list (give columns, or rows)", 2) end
  return use(self, true, function(conn)
    if row[1] == nil then return insert_one(self, conn, t, row) end
    local out = {}
    if rawget(self, "_conn") then -- inside a transaction: its atomicity is enough
      for i, r in ipairs(row) do
        local inserted, m, c, d, v = insert_one(self, conn, t, r)
        if not inserted then return nil, m, c, d, v end
        out[i] = inserted
      end
      return out
    end
    local ok, message, code, detail, vals = conn:transaction(function(tx)
      for i, r in ipairs(row) do
        local inserted, m, c, d, v = insert_one(self, tx, t, r)
        if not inserted then return nil, m, c, d, v end
        out[i] = inserted
      end
      return true
    end)
    if not ok then return nil, message, code, detail, vals end
    return out
  end)
end

local function require_where(self, q, func)
  if self.protect.require_where and #q.groups == 0 and not q.every then
    error(("sql: %s without a condition: add where{…} or :all_rows()"):format(func), 3)
  end
end

--- Changes the rows of a query. Returns how many rows changed.
---
--- `changes` maps columns to values: `sql.null` sets NULL, and `["col +"]` or `["col -"]`
--- adds or subtracts an amount.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(accounts, {balance = 500})); assert(db:insert(accounts, {balance = 0}))
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- db:update(accounts:where{id = 2}, {["balance +"] = 100}) --> 1
--- db:find(accounts, 2).balance --> 100
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail, values`:
---
--- - `constraint`: a constraint failed, and `values` holds the change.
---
--- # Raises
---
--- Raises if `q` is not a query of this database, or if `changes` is not a table.
---@param q std.sql.Query the rows to change
---@param changes table the new values, by column; `"col +"` and `"col -"` add and subtract
---@return integer|nil changed how many rows changed
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail the kind of the constraint, for `constraint`
---@return table? values the change that failed
function Db:update(q, changes)
  check(self, "update")
  q = as_query(q, "update")
  check_query(self, q, "update")
  require_where(self, q, "update")
  if type(changes) ~= "table" or next(changes) == nil then error("sql: update: a table of changes expected", 2) end
  local t = q.table
  local plain, steps = {}, {}
  for k, v in pairs(changes) do
    local name, op = tostring(k):match("^([%w_]+)%s*([%+%-]?)$")
    if not name then error(("sql: update: %q is not a column (or column +/-)"):format(tostring(k)), 2) end
    query.check_column(t, name, 2)
    if op ~= "" then
      local kind = t.columns[name].kind
      if kind ~= "integer" and kind ~= "number" then
        error(("sql: update: %q: %s.%s is not a number"):format(k, t.name, name), 2)
      end
      if type(v) ~= "number" and not (package.loaded["@std.int64"].is(v)) then
        error(("sql: update: %q takes a number"):format(k), 2)
      end
      steps[name] = { op, v }
    else
      plain[name] = v
    end
  end
  for name in pairs(steps) do
    if plain[name] ~= nil then error(("sql: update: %s.%s twice (a value and an increment)"):format(t.name, name), 2) end
  end
  local cols, vals, copy, d, v = prepare_row(self, t, plain, t.opts.before_update, false, 2)
  if not cols then return nil, vals, copy, d, v end
  local dialect = self.driver.dialect
  local dq = dialect.quote
  local st = compile.new_state(dialect, compile_opts(self))
  st.convert = compile.convert
  local sets = {}
  for i, name in ipairs(cols) do sets[#sets + 1] = ("%s = %s"):format(dq(name), compile.bind(st, vals[i], t, name)) end
  local step_names = {}
  for name in pairs(steps) do step_names[#step_names + 1] = name end
  table.sort(step_names)
  for _, name in ipairs(step_names) do
    sets[#sets + 1] = ("%s = %s %s %s"):format(dq(name), dq(name), steps[name][1],
      compile.bind(st, steps[name][2], t, name))
  end
  local text = ("UPDATE %s SET %s"):format(dq(t.name), table.concat(sets, ", "))
  local where = compile.where(st, q)
  if where then text = text .. " WHERE " .. where end
  st.values.n = st.n
  return use(self, true, function(conn)
    local r, message, code, detail = run_changes(conn, text, st.values)
    if not r then return explained(self, conn, t, copy, message, code, detail) end
    return r.changes
  end)
end

--- Deletes the rows of a query. Returns how many rows were deleted.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(accounts, {balance = 500})); assert(db:insert(accounts, {balance = 0}))
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- assert(db:insert(posts, {title = "Draft"}))
--- db:delete(posts:where{published = false}) --> 1
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the delete fails, such as `constraint` for a row
--- that another row refers to.
---
--- # Raises
---
--- Raises if `q` is not a query of this database.
---@param q std.sql.Query the rows to delete
---@return integer|nil deleted how many rows were deleted
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail the kind of the constraint, for `constraint`
function Db:delete(q)
  check(self, "delete")
  q = as_query(q, "delete")
  check_query(self, q, "delete")
  require_where(self, q, "delete")
  local dialect = self.driver.dialect
  local st = compile.new_state(dialect, compile_opts(self))
  st.convert = compile.convert
  local text = "DELETE FROM " .. dialect.quote(q.table.name)
  local where = compile.where(st, q)
  if where then text = text .. " WHERE " .. where end
  st.values.n = st.n
  return use(self, true, function(conn)
    local r, message, code, detail = run_changes(conn, text, st.values)
    if not r then return explained(self, conn, q.table, nil, message, code, detail) end
    return r.changes
  end)
end

---The options of [`upsert`].
---@class std.sql.upsert_options
---@field on string|string[] the unique column or columns that name a conflict; required
---@field update? string[] the columns to update on a conflict (default: the columns of `row`, except `on`)

--- Inserts `row`, or, when a unique column in `opts.on` already has the value, updates the
--- row that has it. Returns the row as stored.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(accounts, {balance = 500})); assert(db:insert(accounts, {balance = 0}))
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- local ana = assert(db:upsert(users, {email = "ana@x.org", name = "Ana B."}, {on = "email"}))
--- ana.name --> "Ana B."
--- db:count(users) --> 2
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail, values`, as [`insert`] does.
---
--- # Raises
---
--- Raises if `t` is not a table of this database, if `row` is not a table, or if `opts`
--- does not name a `on` column.
---@generic Row
---@param t std.sql.Table|{__row: Row} the table to write
---@param row table the row to insert, or to update on a conflict
---@param opts std.sql.upsert_options
---@return Row|nil stored the row as stored
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail the kind of the constraint, for `constraint`
---@return table? values the row that failed
function Db:upsert(t, row, opts)
  check(self, "upsert")
  check_table(self, t, "upsert")
  if type(opts) ~= "table" or opts.on == nil then error("sql: upsert: {on = column(s)} expected", 2) end
  local on = (type(opts.on) == "string" and { opts.on } or opts.on) --[[@as string[] ]]
  for _, c in ipairs(on) do query.check_column(t, c, 2) end
  local cols, vals, copy, d, v = prepare_row(self, t, row, t.opts.before_insert, true, 2)
  if not cols then return nil, vals, copy, d, v end
  local is_on = {}
  for _, c in ipairs(on) do is_on[c] = true end
  local given = {}
  for _, c in ipairs(cols) do given[c] = true end
  local update = opts.update
  if update == nil then
    update = {}
    for _, c in ipairs(cols) do
      if not is_on[c] then update[#update + 1] = c end
    end
  end
  for _, c in ipairs(update) do
    query.check_column(t, c, 2)
    if not given[c] then
      error(("sql: upsert: update names %s, which the row does not give (it would become NULL)"):format(c), 2)
    end
  end
  local dialect = self.driver.dialect
  local dq = dialect.quote
  local names, marks = {}, {}
  for i, c in ipairs(cols) do names[i], marks[i] = dq(c), dialect.placeholder(i) end
  local target = {}
  for i, c in ipairs(on) do target[i] = dq(c) end
  local where = ""
  local function as_set(list)
    local sorted = {}
    for i, c in ipairs(list) do sorted[i] = c end
    table.sort(sorted)
    return table.concat(sorted, ",")
  end
  for _, ix in ipairs(t.opts.indexes or {}) do
    if ix.columns and ix.unique and ix.where and as_set(ix.columns) == as_set(on) then
      where = " WHERE " .. ix.where
    end
  end
  local sets = {}
  for i, c in ipairs(#update > 0 and update or { on[1] }) do sets[i] = ("%s = excluded.%s"):format(dq(c), dq(c)) end
  local text = ("INSERT INTO %s (%s) VALUES (%s) ON CONFLICT (%s)%s DO UPDATE SET %s RETURNING %s"):format(
    dq(t.name), table.concat(names, ", "), table.concat(marks, ", "), table.concat(target, ", "), where,
    table.concat(sets, ", "), returning_list(self, t))
  return use(self, true, function(conn)
    local rows, message, code, detail = run_rows(conn, text, vals)
    if not rows then return explained(self, conn, t, copy, message, code, detail) end
    return values.from_db(t, rows[1])
  end)
end

-- Transactions -----------------------------------------------------------------------

-- What tx's calls raise on a failure, and what tx:rollback raises:
-- transaction() turns them into its return values.
local TxFailure = {}
local Rollback = {}

-- The transaction's handle: db's methods on the transaction's connection,
-- raising on a failure (recorded: a failure caught by fn still prevents
-- the commit, unless a nested transaction rolled it back).
local function new_tx(base, conn, state)
  local view = view_of(base, conn, state)
  return setmetatable({}, {
    __index = function(_, k)
      if k == "rollback" then
        return function(_, message)
          error(setmetatable({ message or "rolled back" }, Rollback), 0)
        end
      end
      local m = Db[k]
      if type(m) ~= "function" or k == "close" or k == "ddl" then return nil end
      return function(_, ...)
        local results = { m(view, ...) }
        if results[1] == nil and results[2] ~= nil then
          local failure = { results[2], results[3], results[4], results[5] }
          if k ~= "transaction" and not state.failure then state.failure = failure end
          error(setmetatable(failure, TxFailure), 0)
        end
        return unpack(results, 1, table.maxn(results))
      end
    end,
  })
end

local function finish(results)
  if not results[1] then
    local err = results[2]
    if getmetatable(err) == Rollback then return nil, err[1] end
    if getmetatable(err) == TxFailure then return nil, err[1], err[2], err[3], err[4] end
    error(err, 0)
  end
  return unpack(results, 2, table.maxn(results))
end

Db._new_tx = function(base, conn, state) return new_tx(base, conn, state) end

local TX = { read = true }

---The options of [`transaction`].
---@class std.sql.transaction_options
---@field read? boolean a read-only snapshot, without the writer's turn (default `false`)

--- Runs `fn(tx)` in a transaction. Returns what `fn` returns, or `true` when it returns nothing.
---
--- The transaction commits when `fn` returns. It rolls back when `fn` raises (the error goes on),
--- when a call on `tx` fails, or when `tx:rollback(message)` is called; the failure is then
--- returned as `nil, message, code, detail, values`. A transaction inside another one is a
--- savepoint. `opts.read` gives a read-only snapshot on a reading connection, without the
--- writer's turn. A write transaction waits for the writer's turn.
---
--- # Examples
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(accounts, {balance = 500})); assert(db:insert(accounts, {balance = 0}))
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- assert(db:transaction(function(tx)
---   local from = assert(tx:find(accounts, 1))
---   tx:update(accounts:where{id = 1}, {balance = from.balance - 100})
---   tx:update(accounts:where{id = 2}, {["balance +"] = 100})
--- end))
--- db:find(accounts, 2).balance --> 100
--- db:close()
--- ```
---
--- Rolled back by `tx:rollback`:
---
--- ```lua
--- # local sql = require("@std.sql")
--- # local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}, name = sql.text{null = true},
--- #   age = sql.integer{null = true}, role = sql.text{default = "reader"}, created_at = sql.time{default = sql.now}})
--- # local posts = sql.table("posts", {id = sql.id(), title = sql.text{default = ""}, published = sql.boolean{default = false}})
--- # local accounts = sql.table("accounts", {id = sql.id(), balance = sql.number{default = 0}})
--- # local db = assert(sql.open("sqlite::memory:", {schema = {users, posts, accounts}}))
--- # assert(db:sync())
--- # assert(db:insert(accounts, {balance = 500})); assert(db:insert(accounts, {balance = 0}))
--- # assert(db:insert(users, {email = "ana@x.org", name = "Ana", age = 31, role = "writer"}))
--- # assert(db:insert(users, {email = "bo@x.org", name = "Bo", age = 17}))
--- local ok, message = db:transaction(function(tx)
---   local from = assert(tx:find(accounts, 1))
---   if from.balance < 1000 then tx:rollback("not enough money") end
--- end)
--- message --> "not enough money"
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail, values` after the rollback: the failure of a call on
--- `tx` (`constraint`, `invalid`), or of `tx:rollback`, which gives its message.
---
--- # Raises
---
--- Raises if `fn` is not a function, if `opts` has an unknown key, or if this task's calls on
--- `db` run inside the transaction.
---@param fn fun(tx: std.sql.db): any the work, with the transaction's connection `tx`
---@param opts? std.sql.transaction_options
---@return any result what `fn` returns, or `true` when it returns nothing
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail the kind of the constraint, for `constraint`
---@return table? values the values of the failure
function Db:transaction(fn, opts)
  check(self, "transaction")
  if type(fn) ~= "function" then bad("transaction", "a function expected") end
  if opts ~= nil and type(opts) ~= "table" then bad("transaction", "options: a table expected") end
  opts = opts or {}
  for k in pairs(opts) do
    if not TX[k] then bad("transaction", ("unknown option '%s'"):format(tostring(k))) end
  end
  local base = rawget(self, "_base") or self
  local function body(conn)
    local state = {}
    return function(dtx)
      local results = { fn(new_tx(base, dtx, state)) }
      if state.failure then return nil, unpack(state.failure, 1, 4) end
      return unpack(results, 1, table.maxn(results))
    end
  end
  local inner = rawget(self, "_conn")
  if inner then -- nested: a savepoint on the same connection
    return finish({ pcall(inner.transaction, inner, body(inner)) })
  end
  local cur = pool.current()
  local conn, release
  if opts.read and self.pool_size > 0 and self.driver.dialect.single_writer then
    local r = reader(self)
    r.held = true
    conn, release = r.conn, function() r.held = false end
  elseif self.driver.dialect.single_writer then
    pool.acquire(self.turn, self.writer)
    conn, release = self.writer, function() pool.release(self.turn) end
    local dialect = self.driver.dialect
    if opts.read and dialect.read_only_sql and dialect.read_write_sql then
      assert(conn:exec(dialect.read_only_sql))
      local give_back = release
      release = function()
        conn:exec(dialect.read_write_sql)
        give_back()
      end
    end
  else
    conn, release = self.writer, function() end
  end
  self.in_tx[cur] = true
  local results = { pcall(conn.transaction, conn, body(conn),
    { mode = opts.read and "deferred" or "immediate" }) }
  self.in_tx[cur] = nil
  release()
  return finish(results)
end

-- Migrations -------------------------------------------------------------------------

local MIGRATE = { dir = true, to = true, down = true, env = true, allow_gaps = true, lock_timeout = true }

local function migration_table(self, conn)
  local dq = self.driver.dialect.quote
  return conn:exec(("CREATE TABLE IF NOT EXISTS %s (%s TEXT PRIMARY KEY, %s TEXT NOT NULL, %s TEXT NOT NULL)"):format(
    dq("schema_migrations"), dq("name"), dq("checksum"), dq("at")))
end

local function read_applied(self, conn)
  local rows, message, code, detail = conn:all("SELECT name, checksum, at FROM " ..
    self.driver.dialect.quote("schema_migrations"))
  if not rows then return nil, message, code, detail end
  return migrate.applied_map(rows)
end

-- Runs one migration's `up` or `down` in its own transaction, waiting
-- for the write lock up to `timeout`: true, or nil, message, code, detail.
local function run_migration(self, file, m, direction, timeout)
  local dialect = self.driver.dialect
  local conn = self.writer
  local fk_off = m.foreign_keys == false and dialect.foreign_keys
  local step = m[direction]
  if step == nil then return nil, ("sql.migrate: %s: it has no %s"):format(file.name, direction), "invalid" end
  if fk_off then conn:exec(dialect.foreign_keys(false)) end
  local p = dialect.placeholder
  local clock = require("@std.time")
  local deadline = clock.now() + timeout
  local results
  while true do
    results = { pcall(conn.transaction, conn, function(dtx)
      local done = dtx:all(("SELECT 1 AS done FROM %s WHERE %s = %s"):format(dialect.quote("schema_migrations"),
        dialect.quote("name"), p(1)), { file.name, n = 1 })
      if direction == "up" and #done > 0 then return true end -- another process ran it
      if direction == "down" and #done == 0 then return true end
      if type(step) == "string" then
        local ok, message, code, detail = dtx:exec(step)
        if not ok then return nil, message, code, detail end
      else
        local state = {}
        step(self._new_tx(self, dtx, state))
        if state.failure then return nil, unpack(state.failure, 1, 4) end
      end
      if fk_off and dialect.foreign_key_check then
        local bad = dtx:all(dialect.foreign_key_check)
        if #bad > 0 then
          return nil, ("a foreign key has no row to refer to (%s)"):format(tostring(bad[1].table)),
            "constraint", "foreign_key"
        end
      end
      if direction == "up" then
        dtx:run(("INSERT INTO %s (name, checksum, at) VALUES (%s, %s, %s)"):format(
            dialect.quote("schema_migrations"), p(1), p(2), p(3)),
          { file.name, file.checksum, values.format_time(clock.now()), n = 3 })
      else
        dtx:run(("DELETE FROM %s WHERE name = %s"):format(dialect.quote("schema_migrations"), p(1)),
          { file.name, n = 1 })
      end
      return true
    end, { mode = "immediate" }) }
    local busy = results[1] and results[2] == nil and results[4] == "busy"
    if not busy or clock.now() >= deadline then break end
    clock.sleep(0.05)
  end
  if fk_off then conn:exec(dialect.foreign_keys(true)) end
  if not results[1] then
    local err = results[2]
    if type(err) == "table" and err[1] then
      return nil, ("sql.migrate: %s: %s"):format(file.name, tostring(err[1])), err[2], err[3]
    end
    return nil, ("sql.migrate: %s: %s"):format(file.name, tostring(err)), "invalid"
  end
  if results[2] == nil then
    return nil, ("sql.migrate: %s: %s"):format(file.name, tostring(results[3])), results[4], results[5]
  end
  return true
end

---The options of [`migrate`].
---@class std.sql.migrate_options
---@field dir? string where the migration files are, when `migrations` gives relative names (default: none)
---@field to? string the migration the database goes to: down to it when it is applied, up to it when it is pending (default: none)
---@field down? integer undoes the last `n` migrations, instead of applying the pending ones (default: none)
---@field env? table the helpers that function migrations use (default: none)
---@field allow_gaps? boolean applies a migration numbered below the applied ones (default `false`)
---@field lock_timeout? number seconds to wait for the lock of each migration (default `60`)

--- Applies the pending migrations, in the order of their numbers, each in its own transaction.
---
--- `migrations` is an @std.embed file system, an object with `list` and `read`, or a table
--- that maps each file name to its text. A migration file returns `up` and `down`, which are
--- SQL text, and `down` undoes `up`.
---
--- # Examples
---
--- ```lua
--- local sql = require("@std.sql")
--- local db = assert(sql.open("sqlite::memory:"))
--- assert(db:migrate({["0001_init.lua"] = 'return { up = [[CREATE TABLE t (x)]], down = [[DROP TABLE t]] }'}))
--- db:sql_read("SELECT count(*) AS n FROM t")[1].n --> 0
--- db:close()
--- ```
---
--- Migrations kept in a directory of the program, embedded in the binary:
---
--- ```lua no-run
--- # local db ---@type std.sql.db
--- local migrations = require("@std.embed").files("migrations/*.lua")
--- assert(db:migrate(migrations, {dir = "migrations"}))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail`. The message names the migration file that failed,
--- and the migrations after it are not applied.
---
--- # Raises
---
--- Raises if `opts` has an unknown key, or if the migrations are not a file system or a table.
---@param migrations any the migration files: an @std.embed file system, or a table of name and text
---@param opts? std.sql.migrate_options
---@return true|nil done true when every pending migration is applied
---@return string? message why it failed, and the file
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:migrate(migrations, opts)
  check(self, "migrate")
  if rawget(self, "_base") then error("sql: migrate: not inside a transaction", 2) end
  opts = opts or {}
  for k in pairs(opts) do
    if not MIGRATE[k] then bad("migrate", ("unknown option '%s'"):format(tostring(k))) end
  end
  local files = migrate.files(migrations, opts.dir, 2)
  local by_name = {}
  for _, f in ipairs(files) do by_name[f.name] = f end
  return pool.with_turn(self.turn, function()
    local ok, message, code, detail = migration_table(self, self.writer)
    if not ok then return nil, message, code, detail end
    local applied
    applied, message, code, detail = read_applied(self, self.writer)
    if not applied then return nil, message, code, detail end
    for _, e in ipairs(migrate.status(files, applied)) do
      if e.problem and not (opts.allow_gaps and e.problem:find("pending", 1, true)) then
        return nil, ("sql.migrate: %s: %s"):format(e.name, e.problem), "invalid"
      end
    end
    -- what to do: the pending ones up (to `to`), or the last ones down
    local plan, direction = {}, "up"
    local done = {}
    for _, f in ipairs(files) do if applied[f.name] then done[#done + 1] = f end end
    if opts.down then
      direction = "down"
      for i = #done, math.max(1, #done - opts.down + 1), -1 do plan[#plan + 1] = done[i] end
    elseif opts.to then
      local target = by_name[opts.to]
      if not target then return nil, ("sql.migrate: no migration %q"):format(tostring(opts.to)), "invalid" end
      if applied[opts.to] then
        direction = "down"
        for i = #done, 1, -1 do
          if done[i].number > target.number or (done[i].number == target.number and done[i].name > target.name) then
            plan[#plan + 1] = done[i]
          end
        end
      else
        for _, f in ipairs(files) do
          if not applied[f.name] then
            plan[#plan + 1] = f
            if f == target then break end
          end
        end
      end
    else
      for _, f in ipairs(files) do if not applied[f.name] then plan[#plan + 1] = f end end
    end
    for _, f in ipairs(plan) do
      local m, err = migrate.load(f, opts.env)
      if not m then return nil, ("sql.migrate: %s: %s"):format(f.name, err), "invalid" end
      local okm, mm, mc, md = run_migration(self, f, m, direction, opts.lock_timeout or migrate.LOCK_TIMEOUT)
      if not okm then return nil, mm, mc, md end
    end
    return true
  end, self.writer)
end

---The options of [`migrations`].
---@class std.sql.migrations_options
---@field dir? string where the files are, for a name that is a relative path (default: none)

--- Returns the migrations' report: one entry per migration, sorted by name. Never fails on
--- what it finds.
---
--- Each entry has `name`, `applied` (whether it is applied), `at` (when it was applied) and
--- `problem` (what is wrong with it, or nil).
---
--- # Examples
---
--- ```lua
--- local sql = require("@std.sql")
--- local db = assert(sql.open("sqlite::memory:"))
--- local report = db:migrations({["0001_init.lua"] = 'return { up = [[SELECT 1]], down = [[SELECT 1]] }'})
--- report[1].name --> "0001_init"
--- report[1].applied --> false
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if `migrations` is not a file system or a table.
---@param migrations any the migration files, as [`migrate`] takes them
---@param opts? std.sql.migrations_options
---@return table[] report one entry per migration, sorted by name
function Db:migrations(migrations, opts)
  check(self, "migrations")
  opts = opts or {}
  local files = migrate.files(migrations, opts.dir, 2)
  local applied = use(self, false, function(conn) return read_applied(self, conn) end) or {}
  return migrate.status(files, applied)
end

-- Sync and diff ---------------------------------------------------------------------------

local SYNC = { destructive = true, drop = true }

-- Checks sync's and diff's options and the driver: the tables to drop.
local function sync_opts(self, func, opts)
  if opts ~= nil and type(opts) ~= "table" then bad(func, "options: a table expected", 3) end
  opts = opts or {}
  for k in pairs(opts) do
    if not SYNC[k] or (func == "diff" and k == "destructive") then
      bad(func, ("unknown option '%s'"):format(tostring(k)), 3)
    end
  end
  if opts.drop ~= nil and type(opts.drop) ~= "table" then bad(func, "drop: a list of table names expected", 3) end
  for _, name in ipairs(opts.drop or {}) do
    if type(name) ~= "string" then bad(func, "drop: a list of table names expected", 3) end
    if diff.internal(name) then bad(func, ("drop: %s is not a table sync may drop"):format(name), 3) end
    if self.tables[name] then bad(func, ("drop: %s is in the schema"):format(name), 3) end
  end
  if not self.driver.dialect.introspect then
    error(("sql: %s: the %s driver cannot describe a database"):format(func, self.driver.name), 3)
  end
  return opts
end

-- Runs fn(tx) under the writer's turn in one immediate transaction with
-- foreign keys off; `keep` false rolls it back: fn's results.
---@return any ...
local function schema_change(self, keep, fn)
  local dialect = self.driver.dialect
  return pool.with_turn(self.turn, function()
    local conn = self.writer
    local fk = dialect.foreign_keys and self.protect.foreign_keys
    if fk then assert(conn:exec(dialect.foreign_keys(false))) end
    local results
    local ok, err = pcall(conn.transaction, conn, function(tx)
      results = { fn(tx) }
      if results[1] == nil or not keep then return nil, "rollback" end
      return true
    end, { mode = "immediate" })
    if fk then assert(conn:exec(dialect.foreign_keys(true))) end
    if not ok then error(err, 0) end
    return unpack(results, 1, table.maxn(results))
  end, self.writer)
end

---The options of [`sync`].
---@class std.sql.sync_options
---@field destructive? boolean allows the changes that lose data (default `false`)
---@field drop? string[] the tables to drop (default: none)

--- Makes the database match the schema: tables, columns and indexes that it lacks are added.
---
--- A `renamed_from` renames a column or a table. A change that loses data waits for
--- `destructive = true`: a dropped column, a changed type, NULL made NOT NULL without a
--- `fill`, and the tables listed in `drop`. A rebuild follows SQLite's 12 steps, and all of it
--- runs in one transaction.
---
--- The report has `applied`, `pending` (what waits for `destructive`) and `lost` (what would be
--- lost). On a failure nothing changes.
---
--- # Examples
---
--- ```lua
--- local sql = require("@std.sql")
--- local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}})
--- local db = assert(sql.open("sqlite::memory:", {schema = {users}}))
--- local report = assert(db:sync())
--- #report.applied > 0 --> true
--- #report.lost --> 0
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` on a failure, with nothing changed.
---
--- # Raises
---
--- Raises if `opts` has an unknown key.
---@param opts? std.sql.sync_options
---@return {applied: string[], pending: string[], lost: string[]}|nil report what was applied, what is pending, and what is lost
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:sync(opts)
  check(self, "sync")
  if rawget(self, "_base") then error("sql: sync: not inside a transaction", 2) end
  opts = sync_opts(self, "sync", opts)
  return schema_change(self, true, function(tx) return diff.sync(tx, self.tables, self.driver.dialect, opts) end)
end

---The options of [`diff`].
---@class std.sql.diff_options
---@field drop? string[] the tables to drop (default: none)

--- Returns the text of a migration file that makes the database match the schema, and that
--- undoes it. The database does not change.
---
--- The text is a Lua file that returns `up` and `down`. A step that loses data is marked with a
--- `-- DESTRUCTIVE` comment. `opts.drop` names the tables to drop.
---
--- # Examples
---
--- ```lua
--- local sql = require("@std.sql")
--- local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}})
--- local db = assert(sql.open("sqlite::memory:", {schema = {users}}))
--- type(assert(db:diff("initial"))) --> "string"
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the database already matches the schema: there is
--- nothing to write.
---
--- # Raises
---
--- Raises if `name` is not a string, or if `opts` has an unknown key.
---@param name string the migration's name, such as `"add_role"`
---@param opts? std.sql.diff_options
---@return string|nil text the migration file's text
---@return string? message why there is no text
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Db:diff(name, opts)
  check(self, "diff")
  if rawget(self, "_base") then error("sql: diff: not inside a transaction", 2) end
  if type(name) ~= "string" then bad("diff", "name: a string expected") end
  opts = sync_opts(self, "diff", opts)
  return schema_change(self, false, function(tx)
    return diff.text(tx, self.tables, self.driver.dialect, name, opts.drop)
  end)
end

--- Returns the statements that this database's dialect runs to create `t`: `CREATE TABLE`,
--- then its indexes. `t` must be in the schema.
---
--- # Examples
---
--- ```lua
--- local sql = require("@std.sql")
--- local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}})
--- local db = assert(sql.open("sqlite::memory:", {schema = {users}}))
--- db:ddl(users)[1]:sub(1, 12) --> "CREATE TABLE"
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if `t` is not a table of this database's schema.
---@param t std.sql.Table a table of the schema
---@return string[] statements the statements, in order
function Db:ddl(t)
  check(self, "ddl")
  if getmetatable(t) ~= schema.Table or self.tables[t.name] ~= t then
    error("sql: ddl: a table of this database's schema expected", 2)
  end
  return schema.ddl(t, self.driver.dialect)
end

--- Closes every connection of the database. Closing it twice does nothing.
---
--- # Examples
---
--- ```lua
--- local sql = require("@std.sql")
--- local db = assert(sql.open("sqlite::memory:"))
--- db:close()
--- db:close()
--- ```
function Db:close()
  if getmetatable(self) ~= Db then error("sql: close: not a database", 2) end
  if self.closed then return end
  self.closed = true
  self.writer:close()
  for _, r in ipairs(self.readers) do r.conn:close() end
end

-- The command ---------------------------------------------------------------------------

---The options of [`command`].
---@class std.sql.command_options
---@field open (fun(): (std.sql.db|nil)) opens the database; required
---@field migrations any the migration files, as [`migrate`] takes them; required
---@field dir? string where the migration files are (default `"migrations"`)
---@field name? string the name of the group of commands (default `"db"`)
---@field env? table the helpers that function migrations use (default: none)

--- Returns an @std.cli group of commands over the program's database and its migrations:
--- `status`, `up`, `down [n] [--yes]`, `new <name>` and `diff <name>`. The last two write files
--- into `dir`, relative to the current directory.
---
--- # Examples
---
--- ```lua no-run
--- # local cli = require("@std.cli")
--- # local schema = {}
--- local app = cli.app("notes", "Keep notes")
--- app:add(sql.command{open = function() return sql.open("sqlite:notes.db", {schema = schema}) end,
---   migrations = require("@std.embed").files("migrations/*.lua"), dir = "migrations"})
--- ```
---
--- # Raises
---
--- Raises if `opts` has no `open` function, or no `migrations`.
---@param opts std.sql.command_options
---@return std.cli.Group group the commands, for [`@std.cli`]
function sql.command(opts)
  return require("@std.sql.internal.command").command(opts, 2)
end

-- Logging ------------------------------------------------------------------------------

-- The fields of a statement's log record: its values by position, each
-- named by its column when @std.sql bound it (hidden ones as "<hidden>").
local function log_values(vals, fields)
  if vals == nil or next(vals) == nil then return end
  local tags = compile.tags[vals]
  if vals[1] == nil and not vals.n then
    local named = {}
    for k, v in pairs(vals) do named[k] = v end
    fields.values = named
    return
  end
  local list, columns = {}, {}
  for i = 1, vals.n or table.maxn(vals) do
    local tag = tags and tags[i]
    local v = vals[i]
    if v == nil then v = "NULL" end
    list[i] = (tag and tag.hidden) and "<hidden>" or v
    columns[i] = tag and tag.name or "?"
  end
  fields.values, fields.columns = list, columns
end

-- `conn` logging each statement through @std.log (the `sql` logger): debug
-- with the SQL, values, time and rows; warn with the error, no values.
function logged(conn)
  local logger = require("@std.log").named("sql")
  local clock = require("@std.time")
  local function call(method, text, vals)
    local start = clock.now()
    local results = { pcall(conn[method], conn, text, vals) }
    local ms = math.floor((clock.now() - start) * 1e6 + 0.5) / 1e3
    if not results[1] or results[2] == nil then
      local err = results[1] and results[3] or results[2]
      local message, code = err, results[1] and results[4] or nil
      if type(err) == "table" then message, code = err[1] or err.message, err[2] end
      logger.warn("statement failed", { sql = text, error = tostring(message), code = code, ms = ms })
      if not results[1] then error(results[2], 0) end
    elseif require("@std.log").enabled("debug", "sql") then
      local fields = { sql = text, ms = ms }
      local r = results[2]
      if method == "all" then fields.rows = #r elseif method == "run" then fields.rows = r.changes end
      log_values(vals, fields)
      logger.debug("statement", fields)
    end
    return unpack(results, 2, table.maxn(results))
  end
  local proxy = {}
  function proxy.run(_, text, vals) return call("run", text, vals) end

  function proxy.all(_, text, vals) return call("all", text, vals) end

  function proxy.exec(_, text) return call("exec", text) end

  -- a statement that does not compile fails here, before it runs
  function proxy.readonly(_, text)
    local only, message, code, detail = conn:readonly(text)
    if only == nil then logger.warn("statement failed", { sql = text, error = tostring(message), code = code }) end
    return only, message, code, detail
  end

  function proxy.transaction(_, fn, opts)
    return conn:transaction(function(tx) return fn(logged(tx)) end, opts)
  end

  return setmetatable(proxy, {
    __index = function(_, k)
      local v = conn[k]
      if type(v) ~= "function" then return v end
      return function(_, ...) return v(conn, ...) end
    end,
  })
end

local OPEN = { schema = true, plain = true, protect = true, log = true, pool = true, driver = true }

---The protections of [`open`].
---@class std.sql.protect_options
---@field require_where? boolean `update` and `delete` need a `where` unless `every` is set (default `true`)
---@field foreign_keys? boolean the database enforces foreign keys (default `true`)
---@field explain? boolean constraint errors name the tables, columns and constraints, never the values (default `true`)
---@field hidden? boolean hidden columns are left out of the rows of a query (default `true`)

---The options of [`open`].
---@class std.sql.open_options
---@field schema? std.sql.Table[] the tables, as a list (default: none)
---@field plain? boolean turns off every protection of `protect` before it applies (default `false`)
---@field protect? std.sql.protect_options the protections (default: all on)
---@field log? boolean logs each statement through @std.log (default `false`)
---@field pool? integer the number of reading connections, `0` for none (default `4`)
---@field driver? table the driver's own options (default: none)

--- Opens a database by URL: `"sqlite:app.db"`, `"sqlite::memory:"`, or the scheme of a driver
--- added by [`use`]. Returns the database.
---
--- # Examples
---
--- ```lua
--- local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}})
--- local db = assert(sql.open("sqlite::memory:", {schema = {users}}))
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the database cannot be opened, and `invalid` for
--- a URL whose scheme no driver serves.
---
--- ```lua
--- local db, message, code = sql.open("nowhere:app.db")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `url` is not a string, or if `opts` has an unknown key.
---@param url string the database's URL
---@param opts? std.sql.open_options
---@return std.sql.db|nil db the database
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function sql.open(url, opts)
  if type(url) ~= "string" then bad("open", "url: a string expected") end
  local scheme, rest = url:match("^([%a][%w+.-]*):(.*)$")
  if not scheme then bad("open", ("url: <scheme>:<rest> expected, got %q"):format(url)) end
  if opts ~= nil and type(opts) ~= "table" then bad("open", "options: a table expected") end
  opts = opts or {}
  for key in pairs(opts) do
    if not OPEN[key] then bad("open", ("unknown option '%s'"):format(tostring(key))) end
  end
  local tables = schema.resolve(opts.schema or {}, 2)
  local driver = drivers[scheme]
  if not driver then return nil, ("sql.open: no driver for %q (sql.use adds one)"):format(scheme), "invalid" end
  if opts.log ~= nil and type(opts.log) ~= "boolean" then bad("open", "log: a boolean expected") end
  local conn, message, code, detail = driver.open(rest, opts.driver or {})
  if not conn then return nil, message, code, detail end
  if opts.log then conn = logged(conn) end
  local protect = { require_where = true, foreign_keys = true, explain = true, hidden = true }
  if opts.plain then
    for k in pairs(protect) do protect[k] = false end
  end
  if opts.protect ~= nil then
    if type(opts.protect) ~= "table" then bad("open", "protect: a table expected") end
    for k, v in pairs(opts.protect) do
      if protect[k] == nil then bad("open", ("protect: unknown protection '%s'"):format(tostring(k))) end
      if type(v) ~= "boolean" then bad("open", ("protect.%s: a boolean expected"):format(k)) end
      protect[k] = v
    end
  end
  local size = opts.pool
  if size == nil then size = 4 end
  if type(size) ~= "number" or size < 0 or size % 1 ~= 0 then bad("open", "pool: a whole number, 0 or more") end
  local dialect = driver.dialect
  if not protect.foreign_keys and dialect.foreign_keys then assert(conn:exec(dialect.foreign_keys(false))) end
  local memory = rest == ":memory:" or conn.memory
  if memory then size = 0 end
  local key
  if driver.dialect.single_writer and not memory then
    key = driver.name .. ":" .. (require("@std.fs").absolute(rest) or rest)
  end
  return (setmetatable({ driver = driver, writer = conn, opts = opts, tables = tables, protect = protect,
    rest = rest, readers = {}, pool_size = size, turn = pool.turn(key), in_tx = {} }, Db))
end

return sql
