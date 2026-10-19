-- @std.sql: a database layer that needs no SQL knowledge and hides
-- nothing (docs/specs/std-sql.md): tables declared in Lua, chained
-- queries that touch the database only when given to `db`, relations
-- without N+1, a pool with one writer at a time, migrations inside the
-- program. Any database through a driver contract; SQLite is included.
local schema = require("@std.sql.internal.schema")
local sqlite_driver = require("@std.sql.internal.sqlite")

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
---@generic T
---@param name string
---@param columns T
---@param opts? table
---@return std.sql.Table
sql.table = schema.table

---`INTEGER PRIMARY KEY` (`{autoincrement = true}`: ids never reused).
---@param opts? table
---@return integer
sql.id = schema.id
---An integer column (an @std.int64 past 2^53).
---@param opts? table
---@return integer
sql.integer = schema.integer
---A REAL column.
---@param opts? table
---@return number
sql.number = schema.number
---A TEXT column.
---@param opts? table
---@return string
sql.text = schema.text
---A boolean, stored as 0/1.
---@param opts? table
---@return boolean
sql.boolean = schema.boolean
---A time: ISO 8601 UTC text of fixed width (`2026-10-13T14:00:00.000Z`).
---@param opts? table
---@return string
sql.time = schema.time
---A JSON value, stored as text.
---@param opts? table
---@return any
sql.json = schema.json
---A BLOB.
---@param opts? table
---@return string
sql.blob = schema.blob
---A UUID, stored as text.
---@param opts? table
---@return string
sql.uuid = schema.uuid
---One of `values` (strings).
---@param values string[]
---@param opts? table
---@return string
sql.enum = schema.enum
---A reference to another table's key: the table, or its name (resolved by
---`sql.open`; for self and mutual references).
---@param target std.sql.Table|string
---@param opts? table
---@return any
sql.ref = schema.ref

---A default: the time of the write.
sql.now = schema.now
---A default: a new UUID v7.
sql.uuid_v7 = schema.uuid_v7
---NULL, in conditions and writes (a Lua table cannot hold nil).
sql.null = schema.null
---JSON's null in a json column (SQL NULL is `sql.null`).
sql.json_null = schema.json_null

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
    return setmetatable({driver = driver, writer = conn, opts = opts, tables = tables}, Db)
end

return sql
