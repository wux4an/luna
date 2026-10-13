-- @std.sqlite: SQLite, a synchronous driver (docs/specs/std-sqlite.md):
-- connections with safe defaults, values bound and never pasted, rows as
-- tables, transactions that cannot be left half done or open. A Lua API
-- over a native core (@std.sqlite.native) around SQLite's amalgamation;
-- the core binds values and builds rows, this file holds the options,
-- the statement cache and the rules.
local core = require("@std.sqlite.native")
local fs = require("@std.fs")
local path_of = require("@std.path")
require("@std.int64") -- integers past 2^53 come back as int64 (and luna build links it)

---@class std.sqlite
local sqlite = {}

---An explicit NULL among named values (a missing key raises).
sqlite.null = core.null

local function bad(func, message, level)
    error(("bad argument to 'sqlite.%s' (%s)"):format(func, message), (level or 2) + 1)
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
    return {changes = conn:changes(), last_id = conn:last_id()}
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

---A loop over rows: call it in a `for`; `close()` releases its statement
---when a loop ends early.
---@class std.sqlite.rows
---@field package st userdata?
---@field package release fun()?
local Rows = {}
Rows.__index = Rows

function Rows:__call()
    if not self.st then return nil end
    local row, message = self.st:step("row", "sqlite.rows")
    if row == false then
        self:close()
        return nil
    end
    if row == nil then
        self:close()
        error(message, 2)
    end
    return row
end

---Releases the loop's statement (reset, and back to the cache).
function Rows:close()
    local st = self.st
    if st then
        self.st = nil
        st:reset()
        if self.release then self.release() end
    end
end

-- Connections ------------------------------------------------------------------------

---A connection to a database.
---@class std.sqlite.connection
---@field package conn userdata
---@field package cache_size integer
---@field package cache table<string, table>
---@field package lru string[]
local Connection = {}
Connection.__index = Connection

-- The running coroutine, or MAIN for the main thread (Lua 5.1 gives nil).
local MAIN = {}
local function current() return coroutine.running() or MAIN end

local function check(self, func)
    if getmetatable(self) ~= Connection then error(("sqlite: %s: not a connection"):format(func), 3) end
    if self.conn:closed() then error(("sqlite: %s: the connection is closed"):format(func), 3) end
    if self.tx_owner and self.tx_owner ~= current() then
        error(("sqlite: %s: the connection is in a transaction of another task"):format(func), 3)
    end
end

local function check_sql(sql, func)
    if type(sql) ~= "string" then
        error(("bad argument #1 to 'sqlite.%s' (string expected, got %s)"):format(func, type(sql)), 3)
    end
end

-- A statement for `sql` from the cache, with a function that gives it back;
-- or nil, message, code, detail (the second value is then the message). A cached statement still held (by a loop)
-- is not shared: another is prepared, finalized when given back.
---@return userdata|nil st
---@return any release
---@return string? code
---@return string? detail
local function acquire(self, sql, func)
    local entry = self.cache[sql]
    if entry and not entry.busy then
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
    if entry then return st, function() st:finalize() end end
    entry = {st = st, busy = true}
    self.cache[sql] = entry
    table.insert(self.lru, 1, sql)
    -- past the size: the least recently used statements that are free go
    for i = #self.lru, 1, -1 do
        if #self.lru <= self.cache_size then break end
        local old = self.cache[self.lru[i]]
        if not old.busy then
            old.st:finalize()
            self.cache[self.lru[i]] = nil
            table.remove(self.lru, i)
        end
    end
    return st, function() entry.busy = false end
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
    local ok, err = pcall(st.bind, st, "sqlite." .. func, ...)
    if not ok then
        st:reset()
        release()
        error(err, 3)
    end
    local results = {fn(st)}
    release()
    return unpack(results, 1, table.maxn(results))
end

---Runs a script: statements separated by `;`, without values (rows are
---discarded). Not atomic: on a failure it returns the message with the
---failing statement's number, and a transaction the script opened is
---rolled back.
---
---```lua
---assert(db:exec("CREATE TABLE t (x); CREATE INDEX t_x ON t (x);"))
---```
---@param script string
---@return true|nil
---@return string? message
---@return string? code
---@return string? detail
function Connection:exec(script)
    check(self, "exec")
    check_sql(script, "exec")
    return self.conn:exec(script, "sqlite.exec")
end

---Runs one statement with its values (`...`, or one table of named
---values): `{changes =, last_id =}`, or nil, message, code, detail.
---
---```lua
---local r = assert(db:run("INSERT INTO users (name) VALUES (?)", "Ana"))
---print(r.last_id)
---```
---@param sql string
---@return {changes: number, last_id: number|userdata}|nil
---@return string? message
---@return string? code
---@return string? detail
function Connection:run(sql, ...)
    local conn = self.conn
    return with_statement(self, sql, "run", function(st) return run(conn, st, "sqlite.run") end, ...)
end

---The first row (a table keyed by column name), nil when there is none,
---or nil, message, code, detail.
---
---```lua
---local user = db:one("SELECT * FROM users WHERE id = ?", 1)
---```
---@param sql string
---@return table|nil
---@return string? message
---@return string? code
---@return string? detail
function Connection:one(sql, ...)
    return with_statement(self, sql, "one", function(st) return one(st, "row", "sqlite.one") end, ...)
end

---Every row, or nil, message, code, detail.
---
---```lua
---for _, u in ipairs(assert(db:all("SELECT name FROM users"))) do print(u.name) end
---```
---@param sql string
---@return table[]|nil
---@return string? message
---@return string? code
---@return string? detail
function Connection:all(sql, ...)
    return with_statement(self, sql, "all", function(st) return all(st, "sqlite.all") end, ...)
end

---The first column of the first row: nil when there is no row (or the
---value is NULL), or nil, message, code, detail.
---
---```lua
---local n = assert(db:value("SELECT count(*) AS n FROM users"))
---```
---@param sql string
---@return any
---@return string? message
---@return string? code
---@return string? detail
function Connection:value(sql, ...)
    return with_statement(self, sql, "value", function(st) return one(st, "value", "sqlite.value") end, ...)
end

---A loop over the rows (errors in the middle raise); nil, message, code,
---detail when the statement cannot be prepared. A loop left with `break`
---holds its statement until `close()`:
---
---```lua
---for row in assert(db:rows("SELECT * FROM users")) do print(row.name) end
---```
---@param sql string
---@return std.sqlite.rows|nil
---@return string? message
---@return string? code
---@return string? detail
function Connection:rows(sql, ...)
    check(self, "rows")
    check_sql(sql, "rows")
    local st, release, code, detail = acquire(self, sql, "rows")
    if not st then return nil, release, code, detail end
    local ok, err = pcall(st.bind, st, "sqlite.rows", ...)
    if not ok then
        st:reset()
        release()
        error(err, 2)
    end
    return setmetatable({st = st, release = release}, Rows)
end

---A statement the caller owns, run many times with other values. Options:
---`array = true` gives rows as arrays in column order (`n` set).
---
---```lua
---local st = assert(db:prepare("SELECT * FROM users WHERE email = ?"))
---local ana = st:one("ana@x.org")
---st:close()
---```
---@param sql string
---@param opts? {array?: boolean}
---@return std.sqlite.statement|nil
---@return string? message
---@return string? code
---@return string? detail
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
    return setmetatable({st = st, owner = self}, sqlite._Statement)
end

-- Transactions -----------------------------------------------------------------------

-- What a call inside a transaction raises on a failure: transaction()
-- catches it and returns its values after the rollback.
local Failure = {}

---The connection as `transaction` gives it to its function: the same
---calls, raising on a failure (an error cannot be ignored and committed).
---@class std.sqlite.tx
local Tx = {}
Tx.__index = function(tx, key)
    local db = rawget(tx, "db")
    if key == "transaction" or key == "prepare" then
        return function(_, ...) return db[key](db, ...) end
    end
    local method = Connection[key]
    if type(method) ~= "function" or key == "close" then return nil end
    return function(_, ...)
        local results = {method(db, ...)}
        if results[1] == nil and results[2] ~= nil then
            error(setmetatable({results[2], results[3], results[4]}, Failure), 0)
        end
        return unpack(results, 1, table.maxn(results))
    end
end

local MODES = {deferred = "DEFERRED", immediate = "IMMEDIATE", exclusive = "EXCLUSIVE"}

local function quiet(conn, sql) conn:exec(sql, "sqlite.transaction") end

---Runs `fn(tx)` in a transaction: committed when `fn` returns (its values,
---or true), rolled back when it raises (the error goes on), returns `nil,
---err` (returned), or when a call on `tx` fails (`nil, message, code,
---detail` returned: inside, `tx`'s calls raise). Nested calls are
---savepoints. `opts.mode`: "immediate" (default), "deferred",
---"exclusive". While it runs, other tasks' calls on this connection raise.
---
---```lua
---assert(db:transaction(function(tx)
---    tx:run("UPDATE accounts SET balance = balance - 100 WHERE id = ?", 1)
---    tx:run("UPDATE accounts SET balance = balance + 100 WHERE id = ?", 2)
---end))
---```
---@param fn fun(tx: std.sqlite.tx): any
---@param opts? {mode?: "immediate"|"deferred"|"exclusive"}
---@return any
---@return string? message
---@return string? code
---@return string? detail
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
    local outer = conn:autocommit()
    local savepoint
    if outer then
        local ok, message, code, detail = conn:exec("BEGIN " .. mode, "sqlite.transaction")
        if not ok then return nil, message:gsub("statement 1: ", ""), code, detail end
        self.tx_owner, self.tx_lost, self.depth = current(), nil, 0
    else
        self.depth = (self.depth or 0) + 1
        savepoint = "luna_sp" .. self.depth
        local ok, message, code, detail = conn:exec("SAVEPOINT " .. savepoint, "sqlite.transaction")
        if not ok then
            self.depth = self.depth - 1
            return nil, message:gsub("statement 1: ", ""), code, detail
        end
    end

    local function finish()
        if outer then self.tx_owner, self.depth = nil, nil else self.depth = self.depth - 1 end
    end
    -- Rolls back what this call opened, unless SQLite already rolled the
    -- whole transaction back (then nothing is left to undo).
    local function rollback()
        if conn:autocommit() then return end
        if outer then quiet(conn, "ROLLBACK")
        else quiet(conn, ("ROLLBACK TO %s; RELEASE %s"):format(savepoint, savepoint)) end
    end
    local function lost(message, code, detail)
        if conn:autocommit() and not self.tx_lost then self.tx_lost = {message, code, detail} end
    end

    local results = {pcall(fn, setmetatable({db = self}, Tx))}
    local n = table.maxn(results)
    if not results[1] then
        local err = results[2]
        if getmetatable(err) == Failure then
            lost(err[1], err[2], err[3])
            rollback()
            finish()
            return nil, err[1], err[2], err[3]
        end
        rollback()
        finish()
        error(err, 0)
    end
    if conn:autocommit() then
        -- the transaction is gone: SQLite rolled it back, or fn ended it
        local gone = self.tx_lost
        finish()
        if gone then return nil, gone[1], gone[2], gone[3] end
        error("sqlite: transaction: the transaction was ended inside its function (COMMIT or ROLLBACK by hand)", 2)
    end
    if results[2] == nil and n >= 3 and results[3] ~= nil then
        rollback()
        finish()
        return unpack(results, 2, n)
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
        return nil, message:gsub("statement 1: ", ""), code, detail
    end
    finish()
    if n < 2 then return true end
    return unpack(results, 2, n)
end

-- Functions and backup ---------------------------------------------------------------

local FUNC = {args = true, deterministic = true, innocuous = true}

---Adds a scalar SQL function written in Lua. Options: `args` (how many,
----1 any: the default), `deterministic`, `innocuous` (usable in views,
---triggers, CHECK, indexes and generated columns; otherwise only in the
---program's own SQL). An error raised inside is the statement's.
---
---```lua
---db:func("slug", function(s) return (s:lower():gsub("%W+", "-")) end, {deterministic = true})
---print(db:value("SELECT slug(title) AS s FROM posts"))
---```
---@param name string
---@param fn function
---@param opts? {args?: integer, deterministic?: boolean, innocuous?: boolean}
---@return true|nil
---@return string? message
---@return string? code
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
    return self.conn:func(name, fn, args, opts.deterministic, opts.innocuous)
end

---Writes a consistent copy of the database to `path` (`VACUUM INTO` a
---temporary next to it, synced, then renamed): a failed backup leaves
---nothing. `"exists"` when `path`'s -wal, -shm or -journal files exist
---(they would be replayed over the copy); raises inside a transaction.
---
---```lua
---assert(db:backup("backups/app.db"))
---```
---@param path string
---@return true|nil
---@return string? message
---@return string? code
function Connection:backup(path)
    check(self, "backup")
    if type(path) ~= "string" or path == "" then bad("backup", "path: a non-empty string expected") end
    if not self.conn:autocommit() then error("sqlite: backup: inside a transaction", 2) end
    for _, suffix in ipairs({"-wal", "-shm", "-journal"}) do
        if fs.lstat(path .. suffix) then
            return nil, ("sqlite.backup: %s%s exists (it would be replayed over the copy)"):format(path, suffix), "exists"
        end
    end
    local temp, message, code = fs.temp_file({dir = path_of.dirname(path), prefix = ".sqlite-"})
    if not temp then return nil, message, code end
    local ok, detail
    self.conn:trusted(true)                 -- the program's own VACUUM, also when untrusted
    ok, message, code, detail = self:run("VACUUM INTO ?", temp)
    self.conn:trusted(false)
    if ok then
        local file
        file, message, code = fs.open(temp, "rw")
        if file then
            ok, message, code = file:sync()
            file:close()
        else
            ok = nil
        end
    end
    if ok then ok, message, code = fs.rename(temp, path) end
    if not ok then
        fs.remove(temp)
        return nil, message, code, detail
    end
    return true
end

---Stops the statement running on this connection (it fails with
---`"timeout"`): for a signal handler or another thread's watchdog.
function Connection:interrupt()
    check(self, "interrupt")
    self.conn:interrupt()
end

---Closes the connection: every statement finalized; twice is fine.
function Connection:close()
    if getmetatable(self) ~= Connection then error("sqlite: close: not a connection", 2) end
    if self.tx_owner then error("sqlite: close: inside a transaction", 2) end
    self.conn:close()
    self.cache, self.lru = {}, {}
end

-- Prepared statements ----------------------------------------------------------------

---A statement prepared by `db:prepare`.
---@class std.sqlite.statement
---@field package st userdata
---@field package owner std.sqlite.connection
local Statement = {}
Statement.__index = Statement
sqlite._Statement = Statement

local function bound(self, func, ...)
    if getmetatable(self) ~= Statement then error(("sqlite: %s: not a statement"):format(func), 3) end
    local ok, err = pcall(self.st.bind, self.st, "sqlite." .. func, ...)
    if not ok then
        if not self.st:open() then error(("sqlite: %s: the statement is closed (or its connection)"):format(func), 3) end
        error(err, 3)
    end
    return self.st
end

---As `db:run`, with this statement.
function Statement:run(...)
    return run(self.owner.conn, bound(self, "run", ...), "sqlite.run")
end

---As `db:one`, with this statement.
function Statement:one(...)
    return one(bound(self, "one", ...), "row", "sqlite.one")
end

---As `db:all`, with this statement.
function Statement:all(...)
    return all(bound(self, "all", ...), "sqlite.all")
end

---As `db:value`, with this statement.
function Statement:value(...)
    return one(bound(self, "value", ...), "value", "sqlite.value")
end

---As `db:rows`, with this statement (held until the loop ends or `close`).
function Statement:rows(...)
    return setmetatable({st = bound(self, "rows", ...)}, Rows)
end

---Each column's `name` and declared `type` (absent for an expression).
---@return {name: string, type: string?}[]
function Statement:columns()
    if not self.st:open() then error("sqlite: columns: the statement is closed (or its connection)", 2) end
    return self.st:columns()
end

---Finalizes the statement; twice is fine.
function Statement:close()
    self.st:finalize()
end

-- Opening ----------------------------------------------------------------------------

local OPEN = {readonly = true, create = true, wal = true, foreign_keys = true, busy_timeout = true,
              synchronous = true, cache = true, timeout = true, untrusted = true}

---Opens the database at `path` (a file, relative to the current
---directory, or `":memory:"`), with safe defaults: WAL, foreign keys, a
---busy timeout of 5 s, defensive mode, `trusted_schema` off. Options:
---`readonly`, `create` (true), `wal` (true), `foreign_keys` (true),
---`busy_timeout` (seconds, 5), `synchronous` ("normal" with WAL, or
---"full"), `cache` (64 statements). nil, message, code, detail on a
---failure.
---
---```lua
---local db = assert(sqlite.open("app.db"))
---```
---@param path string
---@param opts? {readonly?: boolean, create?: boolean, wal?: boolean, foreign_keys?: boolean, busy_timeout?: number, synchronous?: "normal"|"full", cache?: integer}
---@return std.sqlite.connection|nil
---@return string? message
---@return string? code
---@return string? detail
function sqlite.open(path, opts)
    if type(path) ~= "string" or path == "" then bad("open", "path: a non-empty string expected") end
    if opts ~= nil and type(opts) ~= "table" then bad("open", "options: a table expected") end
    opts = opts or {}
    for key in pairs(opts) do
        if not OPEN[key] then bad("open", ("unknown option '%s'"):format(tostring(key))) end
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
    local self = setmetatable({conn = conn, cache_size = cache, cache = {}, lru = {}}, Connection)
    -- the busy timeout first: the pragmas after it may need a lock
    conn:busy_timeout(math.floor(busy * 1000 + 0.5))
    local function setup(sql)
        local ok, m, c, d = conn:exec(sql, "sqlite.open")
        if not ok then
            conn:close()
            return nil, m:gsub("statement 1: ", ""), c, d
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

---A value bound as BLOB, whatever its bytes (a plain string that is not
---valid UTF-8 is a BLOB already).
---
---```lua
---db:run("INSERT INTO files (data) VALUES (?)", sqlite.blob(bytes))
---```
---@param bytes string
---@return userdata
function sqlite.blob(bytes)
    if type(bytes) ~= "string" then bad("blob", "a string expected") end
    return core.blob(bytes)
end

---SQLite's version (`"3.54.0"`).
---
---```lua
---print(sqlite.version())
---```
---@return string
function sqlite.version()
    return core.version()
end

return sqlite
