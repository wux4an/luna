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

-- The CHECK constraints a table's stored DDL names: {name, sql}.
local function named_checks(ddl)
    local out = {}
    for name, body in ddl:gmatch('[Cc][Oo][Nn][Ss][Tt][Rr][Aa][Ii][Nn][Tt]%s+(%b"")%s+[Cc][Hh][Ee][Cc][Kk]%s*(%b())') do
        out[#out + 1] = {name = name:sub(2, -2):gsub('""', '"'), sql = body:sub(2, -2)}
    end
    return out
end

-- The database as @std.sql compares it with a schema (docs/specs/std-sql.md,
-- "Appendix: introspection's description"): its tables (not sqlite_*,
-- virtual or shadow ones), then its views and triggers in creation order.
local function introspect(conn)
    local out = {tables = {}, objects = {}}
    local kinds = {}
    for _, r in ipairs(assert(conn:all("SELECT name, type, strict FROM pragma_table_list WHERE schema = 'main'"))) do
        kinds[r.name] = r
    end
    local objects = assert(conn:all("SELECT type, name, tbl_name, sql FROM sqlite_schema ORDER BY rowid"))
    for _, o in ipairs(objects) do
        local kind = kinds[o.name]
        if o.type == "table" and kind and kind.type == "table" and not o.name:match("^sqlite_") then
            local t = {name = o.name, ddl = o.sql, strict = kind.strict == 1, columns = {}, indexes = {},
                       foreign_keys = {}, checks = named_checks(o.sql),
                       autoincrement = o.sql:upper():find("AUTOINCREMENT", 1, true) ~= nil}
            for _, c in ipairs(assert(conn:all("SELECT * FROM pragma_table_xinfo(?)", {o.name, n = 1}))) do
                t.columns[#t.columns + 1] = {name = c.name, type = c.type, null = c.notnull == 0,
                                             default = c.dflt_value, primary = c.pk, generated = c.hidden ~= 0}
            end
            for _, ix in ipairs(assert(conn:all("SELECT * FROM pragma_index_list(?)", {o.name, n = 1}))) do
                local cols = {}
                for _, c in ipairs(assert(conn:all("SELECT name FROM pragma_index_info(?) ORDER BY seqno",
                                                   {ix.name, n = 1}))) do
                    cols[#cols + 1] = c.name
                end
                t.indexes[#t.indexes + 1] = {name = ix.name, columns = cols, unique = ix.unique == 1,
                                             origin = ix.origin, partial = ix.partial == 1}
            end
            local fks = {}
            for _, f in ipairs(assert(conn:all("SELECT * FROM pragma_foreign_key_list(?) ORDER BY id, seq",
                                               {o.name, n = 1}))) do
                local fk = fks[f.id]
                if not fk then
                    fk = {columns = {}, to = {}, table = f.table, on_delete = f.on_delete, on_update = f.on_update}
                    fks[f.id] = fk
                    t.foreign_keys[#t.foreign_keys + 1] = fk
                end
                fk.columns[#fk.columns + 1] = f.from
                fk.to[#fk.to + 1] = f.to
            end
            out.tables[o.name] = t
        elseif o.type == "index" and o.sql and out.tables[o.tbl_name] then
            for _, ix in ipairs(out.tables[o.tbl_name].indexes) do
                if ix.name == o.name then ix.sql = o.sql end
            end
        elseif o.type == "view" or o.type == "trigger" then
            out.objects[#out.objects + 1] = {kind = o.type, name = o.name, table = o.tbl_name, sql = o.sql}
        end
    end
    return out
end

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
    introspect = introspect,
}

return M
