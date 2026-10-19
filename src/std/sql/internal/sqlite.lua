-- @std.sql's SQLite driver (docs/specs/std-sql.md, "The driver
-- contract"): @std.sqlite behind the contract every driver implements,
-- the reference for other databases. Internal.

local sqlite = require("@std.sqlite")

-- Values as @std.sqlite takes them: one table, positional (an array, `n`
-- for trailing nils) or named.
local function spread(values)
    if values == nil or next(values) == nil then return end
    if values[1] ~= nil or values.n then return unpack(values, 1, values.n or table.maxn(values)) end
    return values
end

---A connection of the SQLite driver.
---@class std.sql.sqlite.conn
---@field package db std.sqlite.connection
local Conn = {}
Conn.__index = Conn

function Conn:run(text, values) return self.db:run(text, spread(values)) end
function Conn:all(text, values) return self.db:all(text, spread(values)) end
function Conn:exec(script) return self.db:exec(script) end
function Conn:readonly(text) return self.db:readonly(text) end
-- fn gets a connection of the same shape over @std.sqlite's tx (whose
-- calls raise on a failure).
function Conn:transaction(fn, opts)
    return self.db:transaction(function(tx) return fn(setmetatable({db = tx}, Conn)) end, opts)
end
function Conn:ok() return not self.closed end
function Conn:close()
    self.closed = true
    self.db:close()
end
function Conn:limit(name) return self.db:limit(name) end

local TIME_GLOB = "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9].[0-9][0-9][0-9]Z"
local H4 = "[0-9a-f][0-9a-f][0-9a-f][0-9a-f]"
local UUID_GLOB = H4 .. H4 .. "-" .. H4 .. "-" .. H4 .. "-" .. H4 .. "-" .. H4 .. H4 .. H4

local M = {name = "sqlite"}

---Opens `rest` (a path, or ":memory:") with @std.sqlite's options.
function M.open(rest, opts)
    local db, message, code, detail = sqlite.open(rest, opts)
    if not db then return nil, message, code, detail end
    return setmetatable({db = db, memory = rest == ":memory:"}, Conn)
end

M.dialect = {
    quote = function(name) return '"' .. name:gsub('"', '""') .. '"' end,
    placeholder = function() return "?" end,
    types = {id = "INTEGER PRIMARY KEY", integer = "INTEGER", number = "REAL", text = "TEXT", boolean = "INTEGER",
             time = "TEXT", json = "TEXT", blob = "BLOB", uuid = "TEXT"},
    returning = true,
    single_writer = true,
    transactional_ddl = true,
    like_case = "insensitive",
    strict_suffix = " STRICT",
    now_default = "(strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))",
    like_escape = "ESCAPE '\\'",
    explain = "EXPLAIN QUERY PLAN ",
    limit = function(limit, offset)
        local text = ("LIMIT %d"):format(limit or -1)
        if offset then text = text .. (" OFFSET %d"):format(offset) end
        return text
    end,
    checks = {
        json = function(c) return ("json_valid(%s)"):format(c) end,
        uuid = function(c) return ("%s GLOB '%s'"):format(c, UUID_GLOB) end,
        time = function(c) return ("%s GLOB '%s'"):format(c, TIME_GLOB) end,
    },
    read_only_sql = "PRAGMA query_only = ON",
    read_write_sql = "PRAGMA query_only = OFF",
    foreign_keys = function(on) return on and "PRAGMA foreign_keys = ON" or "PRAGMA foreign_keys = OFF" end,
    foreign_key_check = "PRAGMA foreign_key_check",
    convert = {blob = {write = sqlite.blob}},
    max_variables = function(conn) return conn:limit("variables") end,
}

return M
