-- @std.sql: a database layer that needs no SQL knowledge and hides
-- nothing (docs/specs/std-sql.md): tables declared in Lua, chained
-- queries that touch the database only when given to `db`, relations
-- without N+1, a pool with one writer at a time, migrations inside the
-- program. Any database through a driver contract; SQLite is included.
local compile = require("@std.sql.internal.compile")
local query = require("@std.sql.internal.query")
local schema = require("@std.sql.internal.schema")
local sqlite_driver = require("@std.sql.internal.sqlite")
local values = require("@std.sql.internal.values")
require("@std.int64") -- keys and integers past 2^53

-- Conditions convert their values by column; a value that cannot be one
-- is a programming error there.
compile.convert = function(t, name, v)
    local out, err = values.to_db(t, name, v)
    if err then error("sql: where: " .. err, 6) end
    return out
end

---@class std.sql
local sql = {}

-- Tables ------------------------------------------------------------------------------

---A table: its columns (a map name -> column), options (`indexes`,
---`primary`, `checks`, `strict`, `nulls`, `renamed_from`,
---`before_insert`, `before_update`) and, through `has_many`, `belongs_to`
---and `has_one`, relations. Raises for a bad declaration.
---
---```lua
---local users = sql.table("users", {id = sql.id(), email = sql.text{unique = true}})
---```
---@type fun(name: string, columns: table<string, any>, opts?: table): std.sql.Table
sql.table = schema.table

---`INTEGER PRIMARY KEY` (`{autoincrement = true}`: ids never reused).
---@type fun(opts?: table): integer
sql.id = schema.id
---An integer column (an @std.int64 past 2^53).
---@type fun(opts?: table): integer
sql.integer = schema.integer
---A REAL column.
---@type fun(opts?: table): number
sql.number = schema.number
---A TEXT column.
---@type fun(opts?: table): string
sql.text = schema.text
---A boolean, stored as 0/1.
---@type fun(opts?: table): boolean
sql.boolean = schema.boolean
---A time: ISO 8601 UTC text of fixed width (`2026-10-13T14:00:00.000Z`).
---@type fun(opts?: table): string
sql.time = schema.time
---A JSON value, stored as text.
---@type fun(opts?: table): any
sql.json = schema.json
---A BLOB.
---@type fun(opts?: table): string
sql.blob = schema.blob
---A UUID, stored as text.
---@type fun(opts?: table): string
sql.uuid = schema.uuid
---One of `values` (strings).
---@type fun(values: string[], opts?: table): string
sql.enum = schema.enum
---A reference to another table's key: the table, or its name (resolved by
---`sql.open`; for self and mutual references).
---@type fun(target: std.sql.Table|string, opts?: table): any
sql.ref = schema.ref

---A default: the time of the write.
---@type fun()
sql.now = schema.now
---A default: a new UUID v7.
---@type fun()
sql.uuid_v7 = schema.uuid_v7
---NULL, in conditions and writes (a Lua table cannot hold nil).
---@type fun()
sql.null = schema.null
---JSON's null in a json column (SQL NULL is `sql.null`).
---@type fun()
sql.json_null = schema.json_null

---Raw SQL in a select list (`users:select("role", sql.raw("count(*) AS n"))`).
---@type fun(text: string)
sql.raw = query.raw

---Escapes LIKE's wildcards in `s` (`%`, `_`, `\`), for `like` patterns.
---@type fun(s: string): string
sql.like_escape = query.like_escape

---Keeps the keys of `input` that `allowed` lists: a new table, or nil,
---message, "invalid" when it holds another (keys, operators and orders
---are code: input passes through here first).
---
---```lua
---local cond = assert(sql.pick(req.query, {"role", "age >="}))
---```
---@type fun(input: table, allowed: string[]): string? code
sql.pick = query.pick

---An empty JSON object, as a default (`{}` in Lua would be ambiguous).
function sql.json_object() return schema.JSON_OBJECT end
---An empty JSON array, as a default.
function sql.json_array() return schema.JSON_ARRAY end

local function bad(func, message, level)
    error(("bad argument to 'sql.%s' (%s)"):format(func, message), (level or 2) + 1)
end

-- Drivers -----------------------------------------------------------------------------

local drivers = {}

local DIALECT_REQUIRED = {"quote", "placeholder", "types"}
local DIALECT_DEFAULTS = {returning = false, single_writer = false, transactional_ddl = true, like_case = "sensitive",
                          strict_suffix = ""}

---A driver for `sql.use`: `name` (the URL scheme), `open(rest, opts)`
---giving a connection (`run`, `all`, `exec`, `readonly`, `transaction`,
---`ok`, `close`), and `dialect` (`quote`, `placeholder`, `types`, and
---optionally `returning`, `upsert`, `limit`, `convert`, `like_case`,
---`single_writer`, `transactional_ddl`, `max_variables`, `introspect`,
---`rebuild`, `explain`). Raises when something required is missing.
---
---```lua
---sql.use(sql.driver({name = "postgres", open = open, dialect = dialect}))
---```
---@param def table
---@return table driver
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
    return {name = def.name, open = def.open, dialect = dialect, _driver = true}
end

---Adds a driver: `sql.open` then opens URLs of its scheme.
---
---```lua
---sql.use(require("luna-postgres"))
---```
---@param driver table a value of `sql.driver`
function sql.use(driver)
    if type(driver) ~= "table" or not driver._driver then bad("use", "a driver (sql.driver) expected") end
    drivers[driver.name] = driver
end

sql.use(sql.driver(sqlite_driver))

-- Databases ---------------------------------------------------------------------------

---A database opened by `sql.open`.
---@class std.sql.db
---@field package driver table
---@field package writer table
---@field package opts table
local Db = {}
Db.__index = Db

local function check(self, func)
    if getmetatable(self) ~= Db then error(("sql: %s: not a database"):format(func), 3) end
    if self.closed then error(("sql: %s: the database is closed"):format(func), 3) end
end

local function check_values(values, func)
    if values ~= nil and type(values) ~= "table" then
        error(("bad argument #2 to 'sql.%s' (values: a table expected, got %s)"):format(func, type(values)), 3)
    end
end

---Runs SQL that writes, with its values (one table: an array, or named):
---`{changes, last_id}`, or nil, message, code, detail. A statement that
---only reads raises (use `sql_read`).
---
---```lua
---assert(db:sql("UPDATE users SET role = ? WHERE id = ?", {"writer", 1}))
---```
---@param text string
---@param values? table
---@return {changes: number, last_id: any}|nil
---@return string? message
---@return string? code
---@return string? detail
function Db:sql(text, values)
    check(self, "sql")
    if type(text) ~= "string" then bad("sql", "SQL text expected") end
    check_values(values, "sql")
    local conn = self.writer
    local only, message, code, detail = conn:readonly(text)
    if only == nil then return nil, message, code, detail end
    if only then error("sql: sql: the statement only reads: use db:sql_read", 2) end
    return conn:run(text, values)
end

---Runs SQL that only reads, with its values: the rows as the driver gives
---them, or nil, message, code, detail. A statement that writes raises.
---
---```lua
---local rows = assert(db:sql_read("SELECT name FROM users WHERE age > ?", {18}))
---```
---@param text string
---@param values? table
---@return table[]|nil
---@return string? message
---@return string? code
---@return string? detail
function Db:sql_read(text, values)
    check(self, "sql_read")
    if type(text) ~= "string" then bad("sql_read", "SQL text expected") end
    check_values(values, "sql_read")
    local conn = self.writer
    local only, message, code, detail = conn:readonly(text)
    if only == nil then return nil, message, code, detail end
    if not only then error("sql: sql_read: the statement writes: use db:sql", 2) end
    return conn:all(text, values)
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
    local protect = db and db.protect or {hidden = true}
    local text, vals = compile.select(q, dialect, {hidden = protect.hidden})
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

local function compile_opts(self) return {hidden = self.protect.hidden} end

-- Runs a SELECT and converts its rows (unless they are raw: group or raw
-- columns).
local function read(self, q, text, vals)
    local rows, message, code, detail = self.writer:all(text, vals)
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

---The rows of a query (or every row of a table), or nil, message, code,
---detail.
---
---```lua
---local writers = assert(db:all(users:where{role = "writer"}:order"-created_at"))
---```
---@param q std.sql.Query|std.sql.Table
---@return table[]|nil
---@return string? message
---@return string? code
---@return string? detail
function Db:all(q)
    check(self, "all")
    q = as_query(q, "all")
    check_query(self, q, "all")
    local text, vals = compile.select(q, self.driver.dialect, compile_opts(self))
    return read(self, q, text, vals)
end

---The first row (by primary key when the query has no order), nil when
---there is none, or nil, message, code, detail.
---
---```lua
---local ana = db:first(users:where{email = "ana@x.org"})
---```
---@param q std.sql.Query|std.sql.Table
---@return table|nil
---@return string? message
---@return string? code
---@return string? detail
function Db:first(q)
    check(self, "first")
    q = as_query(q, "first")
    check_query(self, q, "first")
    if not q.orders and #q.table.primary > 0 then q = q:order(unpack(q.table.primary)) end
    local text, vals = compile.select(q:limit(1), self.driver.dialect, compile_opts(self))
    local rows, message, code, detail = read(self, q, text, vals)
    if not rows then return nil, message, code, detail end
    return rows[1]
end

---The row of `t` (a table or a query of it) whose primary key is `key`,
---nil, or nil, message, code, detail.
---
---```lua
---local u = db:find(users, 1)
---```
---@param t std.sql.Query|std.sql.Table
---@param key any
---@return table|nil
---@return string? message
---@return string? code
---@return string? detail
function Db:find(t, key)
    check(self, "find")
    local q = as_query(t, "find")
    if key == nil then error("sql: find: a key expected (nil finds nothing)", 2) end
    local primary = q.table.primary
    if #primary ~= 1 then error(("sql: find: %s has no single-column key"):format(q.table.name), 2) end
    return self:first(q:where{[primary[1]] = key})
end

---How many rows a query has (without its limit and offset, unless
---`opts.page`), or nil, message, code, detail.
---
---```lua
---print(db:count(posts:where{published = true}))
---```
---@param q std.sql.Query|std.sql.Table
---@param opts? {page?: boolean}
---@return integer|nil
---@return string? message
---@return string? code
---@return string? detail
function Db:count(q, opts)
    check(self, "count")
    q = as_query(q, "count")
    check_query(self, q, "count")
    local text, vals = compile.count(q, self.driver.dialect, compile_opts(self), opts and opts.page)
    local rows, message, code, detail = self.writer:all(text, vals)
    if not rows then return nil, message, code, detail end
    return rows[1].n
end

---Whether a query has a row, or nil, message, code, detail.
---@param q std.sql.Query|std.sql.Table
---@return boolean|nil
---@return string? message
---@return string? code
---@return string? detail
function Db:exists(q)
    check(self, "exists")
    q = as_query(q, "exists")
    local row, message, code, detail = self:first(q)
    if row == nil and message then return nil, message, code, detail end
    return row ~= nil
end

---The database's plan for a query, as text.
---@param q std.sql.Query|std.sql.Table
---@return string|nil
---@return string? message
---@return string? code
---@return string? detail
function Db:explain(q)
    check(self, "explain")
    q = as_query(q, "explain")
    check_query(self, q, "explain")
    local text, vals = compile.select(q, self.driver.dialect, compile_opts(self))
    local rows, message, code, detail = self.writer:all("EXPLAIN QUERY PLAN " .. text, vals)
    if not rows then return nil, message, code, detail end
    local lines = {}
    for i, r in ipairs(rows) do lines[i] = tostring(r.detail) end
    return table.concat(lines, "\n")
end

---The statements this database's dialect runs to create `t`: CREATE
---TABLE, then its indexes. `t` must be in the schema.
---
---```lua
---for _, statement in ipairs(db:ddl(users)) do print(statement) end
---```
---@param t std.sql.Table
---@return string[]
function Db:ddl(t)
    check(self, "ddl")
    if getmetatable(t) ~= schema.Table or self.tables[t.name] ~= t then
        error("sql: ddl: a table of this database's schema expected", 2)
    end
    return schema.ddl(t, self.driver.dialect)
end

---Closes every connection.
function Db:close()
    if getmetatable(self) ~= Db then error("sql: close: not a database", 2) end
    if self.closed then return end
    self.closed = true
    self.writer:close()
end

local OPEN = {schema = true, plain = true, protect = true, log = true, pool = true, driver = true}

---Opens a database by URL (`"sqlite:app.db"`, `"sqlite::memory:"`, or a
---scheme added with `sql.use`). Options: `schema` (the tables), `plain`,
---`protect`, `log`, `pool` (reading connections), `driver` (the driver's
---own options). nil, message, code, detail on a failure (`"invalid"` for
---an unknown scheme).
---
---```lua
---local db = assert(sql.open("sqlite:app.db", {schema = {users, posts}}))
---```
---@param url string
---@param opts? table
---@return std.sql.db|nil
---@return string? message
---@return string? code
---@return string? detail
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
    local conn, message, code, detail = driver.open(rest, opts.driver or {})
    if not conn then return nil, message, code, detail end
    local protect = {require_where = true, foreign_keys = true, explain = true, hidden = true}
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
    return setmetatable({driver = driver, writer = conn, opts = opts, tables = tables, protect = protect}, Db)
end

return sql
