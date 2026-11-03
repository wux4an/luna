-- Opens SQLite databases with safe defaults. Values are bound, never pasted
-- into SQL; rows come back as tables; a transaction cannot be left half done
-- or open. A call runs to its end before it returns: with [`@std.async`] loaded,
-- the other tasks of the program wait meanwhile.
--
-- [`open`] opens a file, or `":memory:"`, and gives a connection. Its methods run
-- SQL with values bound by `?` or by `:name`, and `transaction` groups writes.
-- A failure is returned as `nil, message, code, detail`: `code` is the kind of
-- failure, such as `invalid` or `constraint`, and `detail` is SQLite's reason,
-- such as `sql` or `primary_key`.
--
-- # Examples
--
-- ```lua
-- local db = assert(sqlite.open(":memory:"))
-- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
-- assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))
-- db:value("SELECT count(*) FROM users") --> 1
-- db:close()
-- ```
--
-- # Topics
--
-- ## Opening
-- - [`open`]
--
-- ## Values
-- - [`null`]
-- - [`blob`]
--
-- ## About SQLite
-- - [`version`]

-- Developer notes: a Lua API over the native core @std.sqlite.native; this file
-- holds the options, the statement cache and the rules (internals/specs/std-sqlite.md).

local fs = require("@std.fs")
local path_of = require("@std.path")
local core = require("@std.sqlite.native")
require("@std.int64") -- integers past 2^53 come back as int64 (and luna build links it)

---@class std.sqlite
local sqlite = {}

--- The value that binds as SQL NULL in named values. A missing key raises instead.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT, email TEXT)"))
--- assert(db:run("INSERT INTO users (name, email) VALUES (:name, :email)", { name = "Bo", email = sqlite.null }))
--- db:value("SELECT email IS NULL FROM users") --> 1
--- db:close()
--- ```
sqlite.null = core.null

local function bad(func, message, level)
  error(("bad argument to 'sqlite.%s' (%s)"):format(func, message), (level or 2) + 1)
end

-- Who runs: the @std.async task when the program loaded it (the same
-- object through pcall's worker coroutines), else one owner for all.
local MAIN = {}
local function current()
  local async = package.loaded["@std.async"]
  if async then return async._current() end
  return MAIN
end

-- Statements -------------------------------------------------------------------------

-- What the reading functions share, over a core statement `st` already
-- holding its values. Each resets the statement when it is done with it.

local function run(conn, st, func)
  while true do
    local row, message, code, detail = st:step("row", func)
    if row == false then break end
    if row == nil then
      st:reset()
      return nil, message, code, detail
    end
  end
  st:reset()
  return { changes = conn:changes(), last_id = conn:last_id() }
end

local function one(st, mode, func)
  local row, message, code, detail = st:step(mode, func)
  st:reset()
  if row == false then return nil end
  if row == nil then return nil, message, code, detail end
  return row
end

local function all(st, func)
  local rows = {}
  while true do
    local row, message, code, detail = st:step("row", func)
    if row == false then break end
    if row == nil then
      st:reset()
      return nil, message, code, detail
    end
    rows[#rows + 1] = row
  end
  st:reset()
  return rows
end

--- A loop over the rows of a query, from [`rows`]: call it in a `for`.
---
--- `close` releases the loop's statement when a loop ends early, as its collection does.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE t (x); INSERT INTO t VALUES (1), (2), (3)"))
--- local seen = {}
--- for row in assert(db:rows("SELECT x FROM t ORDER BY x")) do
---   seen[#seen + 1] = row.x
---   if #seen == 2 then break end
--- end
--- seen --> {1, 2}
--- db:close()
--- ```
---@class std.sqlite.rows
---@field package st any? the core's statement
---@field package release fun()?
---@field package check fun()?
---@field package on_error fun(message: string, code: string?, detail: string?)?
---@field package proxy any
local Rows = {}
Rows.__index = Rows

--- Returns the next row of the loop, or nil after the last one.
---
--- A row is a table with the columns by name. The statement is released when the rows end.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE t (x); INSERT INTO t VALUES (1), (2)"))
--- local rows = assert(db:rows("SELECT x FROM t ORDER BY x"))
--- rows().x --> 1
--- rows().x --> 2
--- rows() --> nil
--- db:close()
--- ```
---
--- # Notes
---
--- - A failing step raises its message, after the statement is released.
function Rows:__call()
  if not self.st then return nil end
  if self.check then self.check() end
  local row, message, code, detail = self.st:step("row", "sqlite.rows")
  if row == false then
    self:close()
    return nil
  end
  if row == nil then
    self:close()
    if self.on_error then self.on_error(message, code, detail) end
    error(message, 2)
  end
  return row
end

--- Releases the loop's statement: it is reset and goes back to the cache.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE t (x); INSERT INTO t VALUES (1), (2)"))
--- local rows = assert(db:rows("SELECT x FROM t"))
--- for row in rows do break end
--- rows:close()
--- db:close()
--- ```
function Rows:close()
  local st = self.st
  if st then
    self.st = nil
    if st:open() then st:reset() end
    if self.release then self.release() end
  end
end

-- A loop whose statement goes back when the loop is collected (Lua 5.1
-- runs __gc only for userdata: a proxy carries it).
local function new_rows(fields)
  local rows = setmetatable(fields, Rows)
  local proxy = newproxy(true)
  getmetatable(proxy).__gc = function() rows:close() end
  rows.proxy = proxy
  return rows
end

-- Connections ------------------------------------------------------------------------

--- A connection to one database file, or to memory, from [`open`].
---
--- The methods run SQL with values, and [`transaction`] groups writes.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- db:value("SELECT 1 + 1") --> 2
--- db:close()
--- ```
---
--- # Notes
---
--- - While a transaction is open, a call from another task raises. A connection is
---   for one task at a time; [`@std.sql`] keeps a pool of connections for tasks.
---@class std.sqlite.connection
---@field package conn any the core's connection
---@field package cache_size integer
---@field package cache table<string, table>
---@field package lru string[]
---@field package levels table[]
---@field package tx_owner any
---@field package tx_lost table?
local Connection = {}
Connection.__index = Connection

local function check_owner(self, func, level)
  if self.tx_owner and self.tx_owner ~= current() then
    error(("sqlite: %s: the connection is in a transaction of another task"):format(func), level + 1)
  end
end

local function check(self, func)
  if getmetatable(self) ~= Connection then error(("sqlite: %s: not a connection"):format(func), 3) end
  if self.conn:closed() then error(("sqlite: %s: the connection is closed"):format(func), 3) end
  check_owner(self, func, 3)
end

local function check_sql(sql, func)
  if type(sql) ~= "string" then
    error(("bad argument #1 to 'sqlite.%s' (string expected, got %s)"):format(func, type(sql)), 3)
  end
end

-- A statement for `sql` from the cache and a function that gives it back,
-- or nil, message, code, detail. A cached statement still held (by a loop
-- or a running step) is not shared: another is prepared, finalized when
-- given back.
---@return any st the core's statement, or nil
---@return any release
---@return string? code
---@return string? detail
local function acquire(self, sql, func)
  local entry = self.cache[sql]
  if entry and not entry.busy and not entry.st:running() then
    entry.busy = true
    for i, s in ipairs(self.lru) do
      if s == sql then
        table.remove(self.lru, i)
        break
      end
    end
    table.insert(self.lru, 1, sql)
    return entry.st, function() entry.busy = false end
  end
  local st, message, code, detail = self.conn:prepare(sql, not entry, false, "sqlite." .. func)
  if not st then return nil, message, code, detail end
  if entry then return st, function() if not st:running() then st:finalize() end end end
  entry = { st = st, busy = true }
  self.cache[sql] = entry
  table.insert(self.lru, 1, sql)
  -- past the size: the least recently used statements that are free go
  for i = #self.lru, 1, -1 do
    if #self.lru <= self.cache_size then break end
    local old = self.cache[self.lru[i]]
    if not old.busy and not old.st:running() then
      old.st:finalize()
      self.cache[self.lru[i]] = nil
      table.remove(self.lru, i)
    end
  end
  return st, function() entry.busy = false end
end

-- Binds `...` to `st`: true, or (a value SQLite refuses: too long) nil,
-- message, code, detail; a programming error raises at `level`.
local function bind(st, func, level, ...)
  local ok, bound, message, code, detail = pcall(st.bind, st, func, ...)
  if not ok then
    st:reset()
    error(bound, level + 1)
  end
  if not bound then
    st:reset()
    return nil, message, code, detail
  end
  return true
end

-- Calls `fn(st)` with the cached statement for `sql` holding `...`.
---@return any
---@return any
---@return string?
---@return string?
local function with_statement(self, sql, func, fn, ...)
  check(self, func)
  check_sql(sql, func)
  local st, release, code, detail = acquire(self, sql, func)
  if not st then return nil, release, code, detail end
  local ok, message, c, d = bind(st, "sqlite." .. func, 3, ...)
  if not ok then
    release()
    return nil, message, c, d
  end
  local results = { fn(st) }
  release()
  return unpack(results, 1, table.maxn(results))
end

--- Runs a script of statements separated by `;`, without values, and returns `true`.
---
--- The script is not atomic: the statements before a failing one stay done, and
--- a transaction that the script opened is rolled back. The message names the
--- failing statement by its number. Rows of the statements are discarded.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- db:exec("CREATE TABLE t (x); CREATE INDEX t_x ON t (x)") --> true
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail`:
---
--- - `invalid`: a statement is wrong, such as a table that exists already. The detail is `sql`.
--- - `busy`: another connection holds the lock past `busy_timeout`.
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER)"))
--- local ok, message, code = db:exec("CREATE TABLE users (id INTEGER)")
--- message --> "sqlite.exec: statement 1: table users already exists"
--- code --> "invalid"
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if `script` is not a string, or if the connection is closed.
---
--- # Notes
---
--- - A script takes no values: use [`run`] for a statement with `?`.
---@param script string the statements, separated by `;`
---@return true|nil done true when every statement ran
---@return string? message why it failed, with the number of the statement
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Connection:exec(script)
  check(self, "exec")
  check_sql(script, "exec")
  return self.conn:exec(script, "sqlite.exec")
end

--- Runs one statement with its values, and returns `{changes, last_id}`.
---
--- The values are the arguments after `sql`, in order, or one table of named values
--- for `:name` placeholders. `changes` is the number of rows the statement changed,
--- and `last_id` is the rowid of the last row it inserted.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- local r = assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))
--- r.changes --> 1
--- r.last_id --> 1
--- db:close()
--- ```
---
--- With named values:
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:run("INSERT INTO users (name) VALUES (:name)", { name = "Bo" }))
--- db:value("SELECT name FROM users") --> "Bo"
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail`:
---
--- - `constraint`: a unique, primary key, foreign key or NOT NULL constraint failed.
---   The detail tells which, such as `primary_key`.
--- - `invalid`: the statement is wrong, such as a table that does not exist. The detail is `sql`.
--- - `busy`: another connection holds the lock past `busy_timeout`.
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:run("INSERT INTO users (id, name) VALUES (1, 'Ana')"))
--- local r, message, code, detail = db:run("INSERT INTO users (id, name) VALUES (1, 'Dup')")
--- code --> "constraint"
--- detail --> "primary_key"
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if `sql` is not a string, or if a value cannot be bound: a table, a function
--- or NaN (use [`blob`] for bytes that are not text).
---@param sql string the statement, with `?` or `:name` placeholders
---@param ... any the values, in order; or one table of named values
---@return {changes: number, last_id: number|userdata}|nil result `changes` and `last_id`
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Connection:run(sql, ...)
  local conn = self.conn
  return with_statement(self, sql, "run", function(st) return run(conn, st, "sqlite.run") end, ...)
end

--- Returns the first row, as a table keyed by column name, or `nil` when there is none.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))
--- db:one("SELECT * FROM users WHERE id = ?", 1).name --> "Ana"
--- db:one("SELECT * FROM users WHERE id = ?", 9) --> nil
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement fails, as [`run`] does
--- (`invalid` for a wrong statement, `busy`, `timeout`).
---
--- # Raises
---
--- Raises if `sql` is not a string, or if a value cannot be bound.
---@param sql string
---@param ... any the values, in order; or one table of named values
---@return table|nil row the first row, or nil when there is none
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Connection:one(sql, ...)
  return with_statement(self, sql, "one", function(st) return one(st, "row", "sqlite.one") end, ...)
end

--- Returns every row, as a list of tables keyed by column name.
---
--- An empty result is an empty list. For a big result, read the rows with [`rows`],
--- which holds one row at a time.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:exec("INSERT INTO users (name) VALUES ('Ana'), ('Bo')"))
--- db:all("SELECT name FROM users ORDER BY id")[2].name --> "Bo"
--- #db:all("SELECT name FROM users WHERE id > 9") --> 0
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement fails, as [`run`] does.
---
--- # Raises
---
--- Raises if `sql` is not a string, or if a value cannot be bound.
---@param sql string
---@param ... any the values, in order; or one table of named values
---@return table[]|nil rows every row, in order
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Connection:all(sql, ...)
  return with_statement(self, sql, "all", function(st) return all(st, "sqlite.all") end, ...)
end

--- Returns the first column of the first row, or `nil` when there is no row or the value is `NULL`.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:exec("INSERT INTO users (name) VALUES ('Ana'), ('Bo')"))
--- db:value("SELECT count(*) FROM users") --> 2
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement fails, as [`run`] does.
---
--- # Raises
---
--- Raises if `sql` is not a string, or if a value cannot be bound.
---@param sql string
---@param ... any the values, in order; or one table of named values
---@return any value the first column of the first row
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Connection:value(sql, ...)
  return with_statement(self, sql, "value", function(st) return one(st, "value", "sqlite.value") end, ...)
end

--- Returns a loop over the rows of a statement, one row at a time.
---
--- An error in the middle of the rows raises. A loop left with `break` holds its
--- statement until [`close`] is called on the loop, or until the loop is collected.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:exec("INSERT INTO users (name) VALUES ('Ana'), ('Bo')"))
--- local names = {}
--- for row in assert(db:rows("SELECT name FROM users ORDER BY id")) do
---   names[#names + 1] = row.name
--- end
--- names --> {"Ana", "Bo"}
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement cannot be prepared, as
--- [`run`] does. A failure after the first row raises instead.
---
--- # Raises
---
--- Raises if `sql` is not a string, if a value cannot be bound, or if a row cannot be read.
---@param sql string
---@param ... any the values, in order; or one table of named values
---@return std.sqlite.rows|nil rows the loop over the rows
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Connection:rows(sql, ...)
  check(self, "rows")
  check_sql(sql, "rows")
  local st, release, code, detail = acquire(self, sql, "rows")
  if not st then return nil, release, code, detail end
  local ok, message, c, d = bind(st, "sqlite.rows", 2, ...)
  if not ok then
    release()
    return nil, message, c, d
  end
  return new_rows({ st = st, release = release, check = function() check_owner(self, "rows", 3) end })
end

---The options of [`prepare`].
---@class std.sqlite.prepare_options
---@field array? boolean the rows are arrays in column order, instead of records (default `false`)

--- Prepares a statement that the caller owns, to run many times with other values.
---
--- With `array = true`, each row is a list of values in column order, with `n` set.
--- Otherwise each row is a table keyed by column name. Close the statement with its
--- `close` method when it is no longer needed.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:exec("INSERT INTO users (name) VALUES ('Ana')"))
--- local st = assert(db:prepare("SELECT name FROM users WHERE id = ?"))
--- st:one(1).name --> "Ana"
--- st:close()
--- db:close()
--- ```
---
--- With arrays:
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:exec("INSERT INTO users (name) VALUES ('Ana')"))
--- local st = assert(db:prepare("SELECT id, name FROM users", { array = true }))
--- st:one()[2] --> "Ana"
--- st:close()
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement cannot be prepared, such as
--- `invalid` for a table that does not exist.
---
--- # Raises
---
--- Raises if `sql` is not a string, if `opts` is not a table, or if it has an unknown key.
---@param sql string
---@param opts? std.sqlite.prepare_options
---@return std.sqlite.statement|nil statement the statement, or nil when it cannot be prepared
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Connection:prepare(sql, opts)
  check(self, "prepare")
  check_sql(sql, "prepare")
  if opts ~= nil and type(opts) ~= "table" then bad("prepare", "options: a table expected") end
  opts = opts or {}
  for key in pairs(opts) do
    if key ~= "array" then bad("prepare", ("unknown option '%s'"):format(tostring(key))) end
  end
  local st, message, code, detail = self.conn:prepare(sql, true, opts.array, "sqlite.prepare")
  if not st then return nil, message, code, detail end
  return (setmetatable({ st = st, owner = self }, sqlite._Statement))
end

-- Transactions -----------------------------------------------------------------------

-- What a call inside a transaction raises on a failure: transaction()
-- catches it and returns its values after the rollback.
local Failure = { __tostring = function(f) return tostring(f[1]) end }

local function raise(failure) error(setmetatable(failure, Failure), 0) end

-- Each proxy's connection, never a field of the proxy (no way back to the
-- calls that return errors instead of raising them).
local PROXIED = setmetatable({}, { __mode = "k" })

-- A failure inside the transaction: recorded (SQLite may have rolled the
-- whole transaction back; the innermost level may not commit), then raised.
local function failed(db, message, code, detail)
  local failure = { message, code, detail }
  if db.conn:autocommit() and not db.tx_lost then db.tx_lost = failure end
  local level = db.levels[#db.levels]
  if level and not level.failure then level.failure = failure end
  raise(failure)
end

-- Before a call inside the transaction: the transaction must still exist.
local function alive(db)
  if db.conn:autocommit() then
    raise(db.tx_lost or { "sqlite: the transaction was rolled back by SQLite", "invalid", "sql" })
  end
end

-- Calls `method(target, ...)` raising its failure.
local function guarded(db, method, target, ...)
  alive(db)
  local results = { method(target, ...) }
  if results[1] == nil and results[2] ~= nil then failed(db, results[2], results[3], results[4]) end
  return unpack(results, 1, table.maxn(results))
end

--- The connection that the function of [`transaction`] receives: its statements raise on
--- a failure, so an error cannot be ignored and committed.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:transaction(function(tx)
---   tx:run("INSERT INTO users (name) VALUES (?)", "Cy")
--- end))
--- db:value("SELECT count(*) FROM users") --> 1
--- db:close()
--- ```
---@class std.sqlite.tx
local Tx = {}

-- A statement prepared through a tx: its calls raise too.
local TxStatement = {}
TxStatement.__index = function(proxy, key)
  local entry = PROXIED[proxy]
  local st, db = entry.st, entry.db
  if key == "run" or key == "one" or key == "all" or key == "value" then
    return function(_, ...) return guarded(db, st[key], st, ...) end
  end
  if key == "rows" then
    return function(_, ...)
      alive(db)
      local rows = st:rows(...)
      rows.on_error = function(m, c, d) pcall(failed, db, m, c, d) end
      return rows
    end
  end
  if key == "columns" or key == "close" then return function() return st[key](st) end end
  return nil
end

Tx.__index = function(proxy, key)
  local db = PROXIED[proxy]
  local method = Connection[key]
  if key == "close" or type(method) ~= "function" then return nil end
  if key == "prepare" then
    return function(_, ...)
      local st = guarded(db, method, db, ...)
      local wrapped = setmetatable({}, TxStatement)
      PROXIED[wrapped] = { st = st, db = db }
      return wrapped
    end
  end
  if key == "rows" then
    return function(_, ...)
      local rows = guarded(db, method, db, ...)
      rows.on_error = function(m, c, d) pcall(failed, db, m, c, d) end
      return rows
    end
  end
  if key == "transaction" then
    -- a nested transaction's failure raises too; its savepoint is
    -- already rolled back, so the outer level may still commit if
    -- the function catches it
    return function(_, ...)
      alive(db)
      local results = { method(db, ...) }
      if results[1] == nil and results[2] ~= nil then raise({ results[2], results[3], results[4] }) end
      return unpack(results, 1, table.maxn(results))
    end
  end
  return function(_, ...) return guarded(db, method, db, ...) end
end

local function new_tx(db)
  local proxy = setmetatable({}, Tx)
  PROXIED[proxy] = db
  return proxy
end

local MODES = { deferred = "DEFERRED", immediate = "IMMEDIATE", exclusive = "EXCLUSIVE" }

local function quiet(conn, sql) conn:exec(sql, "sqlite.transaction") end

---The options of [`transaction`].
---@class std.sqlite.transaction_options
---@field mode? "immediate"|"deferred"|"exclusive" the lock that `BEGIN` takes (default `"immediate"`)

--- Runs `fn` inside a transaction: `BEGIN`, then `fn(tx)`, then `COMMIT`.
---
--- `opts.mode` is `"immediate"` by default: the writer takes its lock first, so a
--- `busy` error cannot strike in the middle; `"deferred"` and `"exclusive"` are the others.
--- If `fn` raises, or returns `nil` and a message, the transaction is rolled back and
--- that failure is returned. Otherwise it commits, and `fn`'s values are returned, or
--- `true`. A transaction inside another one is a savepoint.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:transaction(function(tx)
---   tx:run("INSERT INTO users (name) VALUES (?)", "Cy")
---   tx:run("INSERT INTO users (name) VALUES (?)", "Di")
--- end))
--- db:value("SELECT count(*) FROM users") --> 2
--- db:close()
--- ```
---
--- A failure rolls back what `fn` did before it:
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- local ok, message, code = db:transaction(function(tx)
---   tx:run("INSERT INTO users (name) VALUES (?)", "Cy")
---   tx:run("INSERT INTO nowhere VALUES (1)")
--- end)
--- code --> "invalid"
--- db:value("SELECT count(*) FROM users") --> 0
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` after the rollback: the failure of a call in
--- `fn` (`invalid`, `constraint`, `busy`), or a `COMMIT` that fails, such as a deferred
--- foreign key. The connection is never left inside a transaction.
---
--- # Raises
---
--- Raises if `fn` is not a function, if `opts` has an unknown key or a mode that is not
--- one of the three, if `fn` ends the transaction by hand (`COMMIT` or `ROLLBACK` in
--- `exec`), or if another task holds the transaction of this connection.
---@param fn fun(tx: std.sqlite.tx): any
---@param opts? std.sqlite.transaction_options
---@return any result the values of `fn`, or `true` when it returns none
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Connection:transaction(fn, opts)
  check(self, "transaction")
  if type(fn) ~= "function" then bad("transaction", "a function expected") end
  if opts ~= nil and type(opts) ~= "table" then bad("transaction", "options: a table expected") end
  opts = opts or {}
  for key in pairs(opts) do
    if key ~= "mode" then bad("transaction", ("unknown option '%s'"):format(tostring(key))) end
  end
  local mode = MODES[opts.mode or "immediate"]
  if not mode then bad("transaction", "mode: \"immediate\", \"deferred\" or \"exclusive\"") end
  local conn = self.conn
  local levels = self.levels
  local outer = #levels == 0
  local savepoint
  if outer then
    local ok, message, code, detail = conn:exec("BEGIN " .. mode, "sqlite.transaction")
    if not ok then return nil, (message:gsub("statement 1: ", "")), code, detail end
    self.tx_owner, self.tx_lost = current(), nil
  else
    if conn:autocommit() then -- SQLite rolled the outer transaction back
      local lost = self.tx_lost or { "sqlite: the transaction was rolled back by SQLite", "invalid", "sql" }
      return nil, lost[1], lost[2], lost[3]
    end
    savepoint = "luna_sp" .. #levels
    local ok, message, code, detail = conn:exec("SAVEPOINT " .. savepoint, "sqlite.transaction")
    if not ok then return nil, (message:gsub("statement 1: ", "")), code, detail end
  end
  local level = {}
  levels[#levels + 1] = level

  local function finish()
    levels[#levels] = nil
    if outer then self.tx_owner, self.tx_lost = nil, nil end
  end
  -- Rolls back what this call opened, unless SQLite already rolled the
  -- whole transaction back (then nothing is left to undo).
  local function rollback()
    if conn:autocommit() then return end
    if outer then
      quiet(conn, "ROLLBACK")
    else
      quiet(conn, ("ROLLBACK TO %s; RELEASE %s"):format(savepoint, savepoint))
    end
  end
  local function lost()
    local gone = self.tx_lost or { "sqlite: the transaction was rolled back by SQLite", "invalid", "sql" }
    return gone[1], gone[2], gone[3]
  end

  local results = { pcall(fn, new_tx(self)) }
  local n = table.maxn(results)
  if not results[1] then
    local err = results[2]
    rollback()
    finish()
    if getmetatable(err) == Failure then return nil, err[1], err[2], err[3] end
    error(err, 0)
  end
  if conn:autocommit() then
    -- the transaction is gone: SQLite rolled it back, or fn ended it
    local gone = self.tx_lost
    if gone or level.failure then
      local message, code, detail = lost()
      finish()
      return nil, message, code, detail
    end
    finish()
    error("sqlite: transaction: the transaction was ended inside its function (COMMIT or ROLLBACK by hand)", 2)
  end
  if results[2] == nil and n >= 3 and results[3] ~= nil then
    rollback() -- fn's own failure: its values win
    finish()
    return unpack(results --[[@as any[] ]], 2, n)
  end
  if level.failure then -- a failure inside, caught by fn: never committed
    rollback()
    finish()
    return nil, level.failure[1], level.failure[2], level.failure[3]
  end
  local ok, message, code, detail
  if outer then
    ok, message, code, detail = conn:exec("COMMIT", "sqlite.transaction")
  else
    ok, message, code, detail = conn:exec("RELEASE " .. savepoint, "sqlite.transaction")
  end
  if not ok then
    rollback()
    finish()
    return nil, (message:gsub("statement 1: ", "")), code, detail
  end
  finish()
  if n < 2 then return true end
  return unpack(results --[[@as any[] ]], 2, n)
end

-- Functions and backup ---------------------------------------------------------------

local FUNC = { args = true, deterministic = true, innocuous = true }

---The options of [`func`].
---@class std.sqlite.func_options
---@field args? integer the argument count, from -1 (any count) to 127 (default `-1`)
---@field deterministic? boolean the same arguments always give the same result (default `false`)
---@field innocuous? boolean allows the function in views, triggers, CHECK constraints, indexes and generated columns (default `false`)

--- Adds a scalar SQL function written in Lua, for one name and one argument count.
---
--- SQL calls it as `name(...)`, and the function's return is the SQL value. An error
--- that `fn` raises is the error of the statement that called it. Without `innocuous`,
--- the function works only in the program's own SQL.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- db:func("slug", function(s) return (s:lower():gsub("%W+", "-")) end, { deterministic = true })
--- db:value("SELECT slug('Hello World, Lua')") --> "hello-world-lua"
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if `name` is not a non-empty string, if `fn` is not a function, or if `opts` has
--- an unknown key or a value out of range (`args` from -1 to 127).
---@param name string the name that SQL calls
---@param fn function the Lua function; its return is the SQL value
---@param opts? std.sqlite.func_options
---@return true|nil done true when the function is added
---@return string? message why it failed; SQLite refused the function
---@return string? code a stable code, as [`run`] gives them
function Connection:func(name, fn, opts)
  check(self, "func")
  if type(name) ~= "string" or name == "" then bad("func", "name: a non-empty string expected") end
  if type(fn) ~= "function" then bad("func", "a function expected") end
  if opts ~= nil and type(opts) ~= "table" then bad("func", "options: a table expected") end
  opts = opts or {}
  for key in pairs(opts) do
    if not FUNC[key] then bad("func", ("unknown option '%s'"):format(tostring(key))) end
  end
  local args = opts.args or -1
  if type(args) ~= "number" or args % 1 ~= 0 or args < -1 or args > 127 then bad("func", "args: -1 to 127") end
  for _, key in ipairs({ "deterministic", "innocuous" }) do
    if opts[key] ~= nil and type(opts[key]) ~= "boolean" then bad("func", key .. ": a boolean expected") end
  end
  return self.conn:func(name, fn, args, opts.deterministic, opts.innocuous)
end

--- Writes a consistent copy of the database to `path`.
---
--- The copy is made by `VACUUM INTO` a temporary file next to `path`. That file is
--- synced and then renamed over `path`, so a failed backup leaves nothing, and the copy
--- is a snapshot even while other connections write. The backup refuses to run when a
--- `-wal`, `-shm` or `-journal` file of `path` exists, since SQLite would replay it over
--- the copy.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open("app.db"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:backup("app-copy.db"))
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `exists`: a `-wal`, `-shm` or `-journal` file of `path` exists.
---
--- The codes of the file system, such as `permission`, come as they are.
---
--- # Raises
---
--- Raises if `path` is not a non-empty string, or if the connection is inside a transaction.
---@param path string the copy's path
---@return true|nil done true when the copy is written
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Connection:backup(path)
  check(self, "backup")
  if type(path) ~= "string" or path == "" then bad("backup", "path: a non-empty string expected") end
  if not self.conn:autocommit() then error("sqlite: backup: inside a transaction", 2) end
  for _, suffix in ipairs({ "-wal", "-shm", "-journal" }) do
    if fs.lstat(path .. suffix) then
      return nil, ("sqlite.backup: %s%s exists (it would be replayed over the copy)"):format(path, suffix), "exists"
    end
  end
  local temp, message, code = fs.temp_file({ dir = path_of.dirname(path), prefix = ".sqlite-" })
  if not temp then return nil, message, code end
  local ok, detail
  self.conn:trusted(true) -- the program's own VACUUM, also when untrusted
  ok, message, code, detail = pcall(self.run, self, "VACUUM INTO ?", temp)
  self.conn:trusted(false)
  if not ok then
    fs.remove(temp)
    error(message, 0)
  end
  ok = message
  if ok then
    local file
    file, message, code = fs.open(temp, "rw")
    if file then
      ok, message, code = file:sync()
      file:close()
    else
      ok = nil
    end
  else
    message, code = code, detail
    detail = nil
  end
  if ok then ok, message, code = fs.rename(temp, path) end
  if not ok then
    fs.remove(temp)
    return nil, message, code, detail
  end
  return true
end

--- Stops the statement that runs on this connection, which then fails with `timeout`.
---
--- Call it from a signal handler, or from another thread that watches the time.
---
--- # Examples
---
--- ```lua no-run
--- # local db ---@type std.sqlite.connection
--- db:interrupt()
--- ```
function Connection:interrupt()
  check(self, "interrupt")
  self.conn:interrupt()
end

--- Returns whether `sql` only reads: `true` for a `SELECT`, `false` for a write.
---
--- The statement is prepared, not run, so any SQL can be asked about.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- db:readonly("SELECT * FROM users") --> true
--- db:readonly("DELETE FROM users") --> false
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when `sql` cannot be prepared, such as `invalid`
--- for a table that does not exist.
---
--- # Raises
---
--- Raises if `sql` is not a string.
---@param sql string
---@return boolean|nil readonly true when the statement only reads
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Connection:readonly(sql)
  check(self, "readonly")
  check_sql(sql, "readonly")
  local st, release, code, detail = acquire(self, sql, "readonly")
  if not st then return nil, release, code, detail end
  local only = st:readonly()
  release()
  return only
end

local LIMITS = {
  length = true,
  sql_length = true,
  columns = true,
  expression_depth = true,
  compound_select = true,
  variables = true,
  attached = true,
  trigger_depth = true,
}

--- Returns one of the connection's limits, by name.
---
--- The names are `"variables"` (the values bound in one statement), `"length"`,
--- `"sql_length"`, `"columns"`, `"expression_depth"`, `"compound_select"`, `"attached"`
--- and `"trigger_depth"`.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- db:limit("variables") --> 32766
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if `name` is not one of the limits.
---@param name string the limit's name
---@return integer limit the value of the limit
function Connection:limit(name)
  check(self, "limit")
  if not LIMITS[name] then bad("limit", ("unknown limit '%s'"):format(tostring(name))) end
  return self.conn:limit(name)
end

--- Closes the connection: every statement is finalized and the file is closed.
---
--- Closing a closed connection does nothing. The statements of a closed connection raise
--- when they are used.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- db:close()
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if the connection is inside a transaction.
function Connection:close()
  if getmetatable(self) ~= Connection then error("sqlite: close: not a connection", 2) end
  if self.tx_owner then error("sqlite: close: inside a transaction", 2) end
  self.conn:close()
  self.cache, self.lru = {}, {}
end

-- Prepared statements ----------------------------------------------------------------

--- A statement prepared by [`prepare`]: it runs the same SQL many times, with other values.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- local add = assert(db:prepare("INSERT INTO users (name) VALUES (?)"))
--- add:run("Ana").changes --> 1
--- add:run("Bo").changes --> 1
--- add:close()
--- db:close()
--- ```
---
--- # Notes
---
--- - After its connection is closed, or after its own `close`, a statement raises when used.
---@class std.sqlite.statement
---@field package st any the core's statement
---@field package owner std.sqlite.connection
local Statement = {}
Statement.__index = Statement
sqlite._Statement = Statement

-- The core statement holding `...`, or nil, message, code, detail.
local function bound(self, func, ...)
  if getmetatable(self) ~= Statement then error(("sqlite: %s: not a statement"):format(func), 3) end
  if not self.st:open() then error(("sqlite: %s: the statement is closed (or its connection)"):format(func), 3) end
  check_owner(self.owner, func, 3)
  local ok, message, code, detail = bind(self.st, "sqlite." .. func, 3, ...)
  if not ok then return nil, message, code, detail end
  return self.st
end

--- Runs the statement with its values, as [`run`] does, and returns `{changes, last_id}`.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- local add = assert(db:prepare("INSERT INTO users (name) VALUES (?)"))
--- add:run("Ana").last_id --> 1
--- add:close()
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail`, with the codes of [`run`].
---
--- # Raises
---
--- Raises if the statement or its connection is closed, or if a value cannot be bound.
---@param ... any the values, in order; or one table of named values
---@return {changes: number, last_id: number|userdata}|nil result `changes` and `last_id`
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Statement:run(...)
  local st, message, code, detail = bound(self, "run", ...)
  if not st then return nil, message, code, detail end
  return run(self.owner.conn, st, "sqlite.run")
end

--- Returns the first row of the statement, as [`one`] does.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:exec("INSERT INTO users (name) VALUES ('Ana')"))
--- local find = assert(db:prepare("SELECT name FROM users WHERE id = ?"))
--- find:one(1).name --> "Ana"
--- find:close()
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement fails, with the codes of [`run`].
---
--- # Raises
---
--- Raises if the statement or its connection is closed, or if a value cannot be bound.
---@param ... any the values, in order; or one table of named values
---@return table|nil row the first row, or nil when there is none
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Statement:one(...)
  local st, message, code, detail = bound(self, "one", ...)
  if not st then return nil, message, code, detail end
  return one(st, "row", "sqlite.one")
end

--- Returns every row of the statement, as [`all`] does.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:exec("INSERT INTO users (name) VALUES ('Ana'), ('Bo')"))
--- local every = assert(db:prepare("SELECT name FROM users WHERE id >= ?"))
--- every:all(2)[1].name --> "Bo"
--- every:close()
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement fails, with the codes of [`run`].
---
--- # Raises
---
--- Raises if the statement or its connection is closed, or if a value cannot be bound.
---@param ... any the values, in order; or one table of named values
---@return table[]|nil rows every row, in order
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Statement:all(...)
  local st, message, code, detail = bound(self, "all", ...)
  if not st then return nil, message, code, detail end
  return all(st, "sqlite.all")
end

--- Returns the first column of the first row, as [`value`] does.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:exec("INSERT INTO users (name) VALUES ('Ana'), ('Bo')"))
--- local count = assert(db:prepare("SELECT count(*) FROM users WHERE id > ?"))
--- count:value(1) --> 1
--- count:close()
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement fails, with the codes of [`run`].
---
--- # Raises
---
--- Raises if the statement or its connection is closed, or if a value cannot be bound.
---@param ... any the values, in order; or one table of named values
---@return any value the first column of the first row
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Statement:value(...)
  local st, message, code, detail = bound(self, "value", ...)
  if not st then return nil, message, code, detail end
  return one(st, "value", "sqlite.value")
end

--- Returns a loop over the rows of the statement, as [`rows`] does. The statement is held
--- until the loop ends or its `close` is called.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- assert(db:exec("INSERT INTO users (name) VALUES ('Ana'), ('Bo')"))
--- local every = assert(db:prepare("SELECT name FROM users ORDER BY id"))
--- local names = {}
--- for row in assert(every:rows()) do names[#names + 1] = row.name end
--- names --> {"Ana", "Bo"}
--- every:close()
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail` when the statement cannot be run, with the codes of [`run`].
---
--- # Raises
---
--- Raises if the statement or its connection is closed, or if a value cannot be bound.
---@param ... any the values, in order; or one table of named values
---@return std.sqlite.rows|nil rows the loop over the rows
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function Statement:rows(...)
  local st, message, code, detail = bound(self, "rows", ...)
  if not st then return nil, message, code, detail end
  local owner = self.owner
  return new_rows({ st = st, check = function() check_owner(owner, "rows", 3) end })
end

--- Returns whether the statement only reads.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- local every = assert(db:prepare("SELECT * FROM users"))
--- every:readonly() --> true
--- every:close()
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if the statement or its connection is closed.
---@return boolean readonly true when the statement only reads
function Statement:readonly()
  if not self.st:open() then error("sqlite: readonly: the statement is closed (or its connection)", 2) end
  return self.st:readonly()
end

--- Returns each column's `name` and its declared `type`, in order. An expression column
--- has no `type`.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)"))
--- local every = assert(db:prepare("SELECT id, name FROM users"))
--- every:columns()[2].name --> "name"
--- every:columns()[2].type --> "TEXT"
--- every:close()
--- db:close()
--- ```
---
--- # Raises
---
--- Raises if the statement or its connection is closed.
---@return {name: string, type: string?}[] columns the columns, in order
function Statement:columns()
  if not self.st:open() then error("sqlite: columns: the statement is closed (or its connection)", 2) end
  return self.st:columns()
end

--- Finalizes the statement. Closing it twice does nothing.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE users (id INTEGER PRIMARY KEY)"))
--- local every = assert(db:prepare("SELECT * FROM users"))
--- every:close()
--- every:close()
--- db:close()
--- ```
function Statement:close()
  self.st:finalize()
end

-- Opening ----------------------------------------------------------------------------

local OPEN = {
  readonly = true,
  create = true,
  wal = true,
  foreign_keys = true,
  busy_timeout = true,
  synchronous = true,
  cache = true,
  timeout = true,
  untrusted = true,
}
local BOOLEANS = { "readonly", "create", "wal", "foreign_keys", "untrusted" }

---The options of [`open`].
---@class std.sqlite.open_options
---@field readonly? boolean opens the file read-only (default `false`)
---@field create? boolean makes a missing file (default `true`)
---@field wal? boolean uses WAL journaling for a file (default `true`)
---@field foreign_keys? boolean enforces foreign keys (default `true`)
---@field busy_timeout? number seconds to wait for a lock (default `5`)
---@field synchronous? "normal"|"full" the sync mode (default: `"normal"` with WAL, else `"full"`)
---@field cache? integer the statements kept in the cache (default `64`)
---@field timeout? number seconds a statement may run (default: none, or `5` when `untrusted`)
---@field untrusted? boolean the SQL or the file comes from elsewhere (default `false`)

--- Opens the database at `path`: a file, relative to the current directory, or `":memory:"`.
---
--- The defaults are safe: a file uses WAL journaling, foreign keys are on, a lock is waited
--- for 5 seconds (`busy_timeout`), the library's defensive mode is on, and `trusted_schema`
--- is off.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- db:value("SELECT 1 + 1") --> 2
--- db:close()
--- ```
---
--- With a file, and a shorter lock wait:
---
--- ```lua
--- local db = assert(sqlite.open("app.db", { busy_timeout = 2 }))
--- db:value("PRAGMA journal_mode") --> "wal"
--- db:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, detail`:
---
--- - `not_found`: the directory of `path` does not exist, or `readonly` is set and the file
---   does not exist.
--- - `io`: the file system cannot use WAL, or another input and output failure happened.
--- - `invalid`: `untrusted` is set and the file fails `PRAGMA quick_check`. The detail is `corrupt`.
---
--- ```lua
--- local db, message, code = sqlite.open("missing_dir/app.db")
--- code --> "not_found"
--- ```
---
--- # Raises
---
--- Raises if `path` is not a non-empty string, if `opts` is not a table, if it has an
--- unknown key, or if a value has the wrong type or range.
---
--- # Notes
---
--- - A file is opened with WAL unless `wal` is `false`, `readonly` is set, or the path is
---   `":memory:"`.
---@param path string the file's path, or `":memory:"`
---@param opts? std.sqlite.open_options
---@return std.sqlite.connection|nil connection the connection
---@return string? message why it failed
---@return string? code a stable code (see Errors)
---@return string? detail SQLite's reason for the code
function sqlite.open(path, opts)
  if type(path) ~= "string" or path == "" then bad("open", "path: a non-empty string expected") end
  if opts ~= nil and type(opts) ~= "table" then bad("open", "options: a table expected") end
  opts = opts or {}
  for key in pairs(opts) do
    if not OPEN[key] then bad("open", ("unknown option '%s'"):format(tostring(key))) end
  end
  for _, key in ipairs(BOOLEANS) do
    if opts[key] ~= nil and type(opts[key]) ~= "boolean" then bad("open", key .. ": a boolean expected") end
  end
  local busy = opts.busy_timeout
  if busy == nil then busy = 5 end
  if type(busy) ~= "number" or busy < 0 or busy ~= busy then bad("open", "busy_timeout: seconds, 0 or more") end
  local cache = opts.cache
  if cache == nil then cache = 64 end
  if type(cache) ~= "number" or cache < 0 or cache % 1 ~= 0 then bad("open", "cache: a whole number, 0 or more") end
  local timeout = opts.timeout
  if timeout == nil and opts.untrusted then timeout = 5 end
  if timeout ~= nil and (type(timeout) ~= "number" or timeout < 0 or timeout ~= timeout) then
    bad("open", "timeout: seconds, 0 or more")
  end
  local sync = opts.synchronous
  if sync ~= nil and sync ~= "normal" and sync ~= "full" then bad("open", "synchronous: \"normal\" or \"full\"") end
  local readonly = opts.readonly == true
  local create = not readonly and opts.create ~= false
  local conn, message, code, detail = core.open(path, readonly, create, "sqlite.open")
  if not conn then return nil, message, code, detail end
  local self = setmetatable({ conn = conn, cache_size = cache, cache = {}, lru = {}, levels = {} }, Connection)
  -- the busy timeout first: the pragmas after it may need a lock
  conn:busy_timeout(busy * 1000)
  local function setup(sql)
    local ok, m, c, d = conn:exec(sql, "sqlite.open")
    if not ok then
      conn:close()
      return nil, (m:gsub("statement %d+: ", "")), c, d
    end
    return true
  end
  local ok
  ok, message, code, detail = setup(("PRAGMA foreign_keys = %s"):format(opts.foreign_keys == false and "OFF" or "ON"))
  if not ok then return nil, message, code, detail end
  local wal = opts.wal ~= false and not readonly and path ~= ":memory:"
  if wal then
    local mode
    mode, message, code, detail = self:value("PRAGMA journal_mode = WAL")
    if mode ~= "wal" then
      conn:close()
      if mode == nil and message then return nil, message, code, detail end
      return nil, ("sqlite.open: %s: the file system cannot do WAL (journal mode %s)"):format(path, tostring(mode)), "io"
    end
  end
  if not readonly then
    ok, message, code, detail = setup(("PRAGMA synchronous = %s"):format(
      sync == "full" and "FULL" or (wal and "NORMAL" or "FULL")))
    if not ok then return nil, message, code, detail end
  end
  if timeout and timeout > 0 then conn:timeout(timeout) end
  if opts.untrusted then
    -- the file's checks, then the limits and the authorizer
    ok, message, code, detail = setup("PRAGMA cell_size_check = ON; PRAGMA mmap_size = 0;")
    if not ok then return nil, message, code, detail end
    local check_result
    check_result, message, code, detail = self:value("PRAGMA quick_check")
    if check_result ~= "ok" then
      conn:close()
      if check_result == nil and message then return nil, message, code, detail end
      return nil, ("sqlite.open: %s: the file is damaged (%s)"):format(path, tostring(check_result)), "invalid",
        "corrupt"
    end
    conn:untrusted()
  end
  return self
end

--- Returns a value that binds as a BLOB, whatever its bytes are.
---
--- A plain string that is not valid UTF-8 already binds as a BLOB. This makes any string
--- one, so the bytes are stored as they are.
---
--- # Examples
---
--- ```lua
--- local db = assert(sqlite.open(":memory:"))
--- assert(db:exec("CREATE TABLE files (data BLOB)"))
--- assert(db:run("INSERT INTO files (data) VALUES (?)", sqlite.blob("\0\1\2")))
--- db:value("SELECT length(data) FROM files") --> 3
--- db:close()
--- ```
---@param bytes string the bytes, whatever they are
---@return userdata blob the value to bind
function sqlite.blob(bytes)
  if type(bytes) ~= "string" then bad("blob", "a string expected") end
  return core.blob(bytes)
end

--- Returns the version of the SQLite library, such as `"3.54.0"`.
---
--- # Examples
---
--- ```lua
--- sqlite.version() --> "3.54.0"
--- ```
---@return string version the version, as `major.minor.patch`
function sqlite.version()
  return core.version()
end

return sqlite
