-- @std.sql's tables (docs/specs/std-sql.md, "Tables", "The DDL",
-- "Defaults"): column constructors, tables and their options, relations,
-- references resolved by name, and the DDL a dialect runs to create a
-- table. Internal.

local json = require("@std.json")

local M = {}

-- Markers ------------------------------------------------------------------------------

local function marker(name) return setmetatable({}, {__tostring = function() return "sql." .. name end}) end

M.now = marker("now")
M.uuid_v7 = marker("uuid_v7")
M.null = marker("null")
M.json_null = marker("json_null")

-- Empty JSON values: a plain empty Lua table would be ambiguous.
M.JSON_OBJECT = marker("json_object()")
M.JSON_ARRAY = marker("json_array()")

-- Columns --------------------------------------------------------------------------------

---A column of a table.
---@class std.sql.column
---@field kind string
---@field name string? (set by sql.table)
---@field opts table
local Column = {}
Column.__index = Column
M.Column = Column

-- Options each kind takes, beyond the ones every column takes.
local COMMON = {null = true, default = true, unique = true, check = true, index = true, hidden = true,
                validate = true, renamed_from = true, fill = true, using = true}
local EXTRA = {
    id = {autoincrement = true},
    ref = {on_delete = true, on_update = true},
}
local ACTIONS = {cascade = "CASCADE", restrict = "RESTRICT", set_null = "SET NULL", no_action = "NO ACTION"}

local function column(kind, opts, level, extra)
    if opts ~= nil and type(opts) ~= "table" then
        error(("sql.%s: options: a table expected, got %s"):format(kind, type(opts)), level + 1)
    end
    opts = opts or {}
    local allowed = EXTRA[kind] or {}
    for key in pairs(opts) do
        if not COMMON[key] and not allowed[key] then
            error(("sql.%s: unknown option '%s'"):format(kind, tostring(key)), level + 1)
        end
    end
    for _, key in ipairs({"on_delete", "on_update"}) do
        if opts[key] ~= nil and not ACTIONS[opts[key]] then
            error(("sql.%s: %s: cascade, restrict, set_null or no_action expected"):format(kind, key), level + 1)
        end
    end
    local c = setmetatable({kind = kind, opts = opts}, Column)
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

function M.id(opts) return column("id", opts, 2) end
function M.integer(opts) return column("integer", opts, 2) end
function M.number(opts) return column("number", opts, 2) end
function M.text(opts) return column("text", opts, 2) end
function M.boolean(opts) return column("boolean", opts, 2) end
function M.time(opts) return column("time", opts, 2) end
function M.json(opts) return column("json", opts, 2) end
function M.blob(opts) return column("blob", opts, 2) end
function M.uuid(opts) return column("uuid", opts, 2) end

function M.enum(values, opts)
    if type(values) ~= "table" or #values == 0 then error("sql.enum: values: a list of strings expected", 2) end
    for _, v in ipairs(values) do
        if type(v) ~= "string" then error("sql.enum: values: a list of strings expected", 2) end
    end
    return column("enum", opts, 2, {values = values})
end

function M.ref(target, opts)
    if type(target) ~= "string" and getmetatable(target) ~= M.Table then
        error("sql.ref: a table or a table's name expected", 2)
    end
    local c = column("ref", opts, 2, {target = target})
    if c.opts.on_delete == "set_null" or c.opts.on_update == "set_null" then
        if c.opts.null ~= true then error("sql.ref: set_null needs null = true", 2) end
    end
    return c
end

-- Tables ---------------------------------------------------------------------------------

---A table: its columns, options and relations; queries start from it.
---A table answers the query methods as a query of all its rows. `Row`
---is the row class a program declares (`---@type std.sql.Table<User>`);
---`__row` exists only for LuaLS.
---@class std.sql.Table<Row>: { __row: Row }
---@field name string
---@field columns table<string, std.sql.column>
---@field column_order string[] the columns, the primary key first, then by name
---@field opts table
---@field relations table<string, table>
---@field primary string[]
local Table = {}
Table.__index = Table
M.Table = Table

local TABLE = {indexes = true, primary = true, checks = true, strict = true, nulls = true, renamed_from = true,
               before_insert = true, before_update = true}

local function check_name(name, what, level)
    if type(name) ~= "string" or not name:match("^[%a_][%w_]*$") then
        error(("sql.table: %s: a name of letters, digits and _ expected, got %s"):format(what, tostring(name)), level + 1)
    end
end

function M.table(name, columns, opts)
    check_name(name, "name", 2)
    if type(columns) ~= "table" then error("sql.table: columns: a table expected", 2) end
    if opts ~= nil and type(opts) ~= "table" then error("sql.table: options: a table expected", 2) end
    opts = opts or {}
    for key in pairs(opts) do
        if not TABLE[key] then error(("sql.table: unknown option '%s'"):format(tostring(key)), 2) end
    end
    if opts.nulls ~= nil and opts.nulls ~= "explicit" and opts.nulls ~= "implicit" then
        error('sql.table: nulls: "explicit" or "implicit" expected', 2)
    end
    local t = setmetatable({name = name, columns = {}, opts = opts, relations = {}}, Table)
    local ids = 0
    for cname, col in pairs(columns) do
        check_name(cname, "column", 2)
        if getmetatable(col) ~= Column then
            error(("sql.table: %s.%s: a column (sql.text(), sql.integer()…) expected"):format(name, cname), 2)
        end
        -- each table gets its own copy: one constructor's value may serve two tables
        local own = setmetatable({}, Column)
        for k, v in pairs(col) do own[k] = v end
        own.name = cname
        t.columns[cname] = own
        if own.kind == "id" then ids = ids + 1 end
    end
    if next(t.columns) == nil then error("sql.table: " .. name .. ": no column", 2) end
    if ids > 1 then error("sql.table: " .. name .. ": more than one sql.id()", 2) end
    if ids == 1 and opts.primary then error("sql.table: " .. name .. ": sql.id() and primary together", 2) end
    local primary = {}
    if opts.primary then
        if type(opts.primary) ~= "table" or #opts.primary == 0 then
            error("sql.table: primary: a list of columns expected", 2)
        end
        for _, c in ipairs(opts.primary) do
            if not t.columns[c] then error(("sql.table: %s: primary: no column %q"):format(name, tostring(c)), 2) end
            primary[#primary + 1] = c
        end
    else
        for cname, col in pairs(t.columns) do
            if col.kind == "id" then primary = {cname} end
        end
    end
    t.primary = primary
    for _, index in ipairs(opts.indexes or {}) do
        local cols = index.columns or index
        if type(cols) ~= "table" or #cols == 0 then error("sql.table: indexes: lists of columns expected", 2) end
        for _, c in ipairs(cols) do
            if not t.columns[c] then error(("sql.table: %s: index: no column %q"):format(name, tostring(c)), 2) end
        end
    end
    for cname in pairs(opts.checks or {}) do check_name(cname, "check", 2) end
    -- the order: the primary key (sorted), then the other columns by name
    local in_primary, first, rest = {}, {}, {}
    for _, c in ipairs(primary) do in_primary[c] = true end
    for cname in pairs(t.columns) do
        if in_primary[cname] then first[#first + 1] = cname else rest[#rest + 1] = cname end
    end
    table.sort(first)
    table.sort(rest)
    for _, c in ipairs(rest) do first[#first + 1] = c end
    t.column_order = first
    return t
end

-- A table answers the query methods as a query of all its rows (one
-- function each, so LuaLS knows them with their row type; the query
-- module is required when called, as it requires this one).
local function query_of(name, t, ...)
    if getmetatable(t) ~= Table then error(("sql: %s: a table expected"):format(name), 3) end
    local query = require("@std.sql.internal.query")
    return query.Query[name](query.new(t), ...)
end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.where(self, ...) return query_of("where", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.or_where(self, ...) return query_of("or_where", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.select(self, ...) return query_of("select", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.order(self, ...) return query_of("order", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.limit(self, ...) return query_of("limit", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.offset(self, ...) return query_of("offset", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.group(self, ...) return query_of("group", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.having(self, ...) return query_of("having", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.all_rows(self, ...) return query_of("all_rows", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.with(self, ...) return query_of("with", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.join(self, ...) return query_of("join", self, ...) end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Table.left_join(self, ...) return query_of("left_join", self, ...) end

-- Relations ------------------------------------------------------------------------------

local function relation(self, kind, name, target, key, level)
    if getmetatable(self) ~= Table then error(("sql: %s: not a table"):format(kind), level + 1) end
    check_name(name, "relation", level + 1)
    if self.columns[name] then
        error(("sql: %s: %s.%s is a column: a relation needs another name"):format(kind, self.name, name), level + 1)
    end
    if self.relations[name] then
        error(("sql: %s: %s.%s twice"):format(kind, self.name, name), level + 1)
    end
    if getmetatable(target) ~= Table then error(("sql: %s: a table expected"):format(kind), level + 1) end
    local r = {kind = kind, name = name, target = target}
    if type(key) == "table" then
        if kind ~= "has_many" or getmetatable(key.through) ~= Table then
            error(("sql: %s: {through = table, from = …, to = …} is for has_many"):format(kind), level + 1)
        end
        for _, side in ipairs({"from", "to"}) do
            if not key.through.columns[key[side]] then
                error(("sql: has_many: %s: no column %q"):format(key.through.name, tostring(key[side])), level + 1)
            end
        end
        r.through, r.from, r.to = key.through, key.from, key.to
    else
        -- the key lives on the child: target for has_many/has_one, self for belongs_to
        local holder = kind == "belongs_to" and self or target
        if not holder.columns[key] then
            error(("sql: %s: %s has no column %q"):format(kind, holder.name, tostring(key)), level + 1)
        end
        r.key = key
    end
    self.relations[name] = r
    return self
end

function Table:has_many(name, target, key) return relation(self, "has_many", name, target, key, 2) end
function Table:belongs_to(name, target, key) return relation(self, "belongs_to", name, target, key, 2) end
function Table:has_one(name, target, key) return relation(self, "has_one", name, target, key, 2) end

-- Resolution -----------------------------------------------------------------------------

---Checks a schema (a list of tables) and resolves references by name:
---a map name -> table. Raises (at `level`) for duplicates, unknown
---tables and references to a table without a single-column key.
function M.resolve(tables, level)
    if type(tables) ~= "table" then error("sql.open: schema: a list of tables expected", level + 1) end
    local by_name = {}
    for _, t in ipairs(tables) do
        if getmetatable(t) ~= Table then error("sql.open: schema: a list of tables (sql.table) expected", level + 1) end
        if by_name[t.name] and by_name[t.name] ~= t then
            error(("sql.open: schema: two tables named %q"):format(t.name), level + 1)
        end
        by_name[t.name] = t
    end
    for _, t in ipairs(tables) do
        for _, col in pairs(t.columns) do
            if col.kind == "ref" then
                local target = col.target
                if type(target) == "string" then target = by_name[target] end
                if not target or by_name[target.name] ~= target then
                    error(("sql.open: %s.%s refers to %s, which is not in the schema"):format(
                        t.name, col.name, type(col.target) == "string" and col.target or col.target.name), level + 1)
                end
                if #target.primary ~= 1 then
                    error(("sql.open: %s.%s refers to %s, which has no single-column key"):format(
                        t.name, col.name, target.name), level + 1)
                end
                col.resolved = target
            end
        end
        for _, r in pairs(t.relations) do
            if by_name[r.target.name] ~= r.target then
                error(("sql.open: %s.%s: %s is not in the schema"):format(t.name, r.name, r.target.name), level + 1)
            end
        end
    end
    return by_name
end

-- DDL ------------------------------------------------------------------------------------

local function literal(value)
    if type(value) == "string" then return "'" .. value:gsub("'", "''") .. "'" end
    if type(value) == "number" then
        if value ~= value or value == math.huge or value == -math.huge then error("sql: a default must be finite", 4) end
        if value == math.floor(value) and math.abs(value) < 2 ^ 53 then return ("%d"):format(value) end
        return ("%.17g"):format(value)
    end
    if type(value) == "boolean" then return value and "1" or "0" end
    error("sql: a default of type " .. type(value) .. " has no SQL form", 4)
end

-- The DDL default of a column, or nil (none, or filled in Lua).
local function default_sql(col, dialect)
    local d = col.opts.default
    if d == nil or d == M.uuid_v7 then return nil end
    if d == M.now then return dialect.now_default end
    if col.kind == "json" then
        if d == M.JSON_OBJECT then return "'{}'" end
        if d == M.JSON_ARRAY then return "'[]'" end
        if d == M.json_null then return "'null'" end
        return literal(json.encode(d))
    end
    return literal(d)
end

-- Whether a column takes NULL.
function M.nullable(t, col)
    if col.kind == "id" then return false end
    if t.opts.nulls == "implicit" then return col.opts.null ~= false end
    return col.opts.null == true
end

-- The SQL type of a column (a reference takes its target key's).
function M.sql_type(col, dialect)
    if col.kind == "id" then return dialect.types.id end
    local kind = col.kind
    if kind == "ref" then
        local target = col.resolved
        local key = target.columns[target.primary[1]]
        kind = key.kind == "id" and "integer" or key.kind
    elseif kind == "enum" then
        kind = "text"
    end
    return dialect.types[kind]
end

---A column's definition: name, type, NOT NULL, DEFAULT, UNIQUE,
---REFERENCES (its checks are table constraints).
function M.column_def(t, cname, dialect)
    local q = dialect.quote
    local col = t.columns[cname]
    local parts = {q(cname)}
    if col.kind == "id" then
        parts[#parts + 1] = dialect.types.id
        if col.opts.autoincrement then parts[#parts + 1] = "AUTOINCREMENT" end
        return table.concat(parts, " ")
    end
    parts[#parts + 1] = M.sql_type(col, dialect)
    if not M.nullable(t, col) then parts[#parts + 1] = "NOT NULL" end
    local d = default_sql(col, dialect)
    if d then parts[#parts + 1] = "DEFAULT " .. d end
    if col.opts.unique then parts[#parts + 1] = "UNIQUE" end
    if col.kind == "ref" then
        local target = col.resolved
        parts[#parts + 1] = ("REFERENCES %s (%s)"):format(q(target.name), q(target.primary[1]))
        if col.opts.on_delete then parts[#parts + 1] = "ON DELETE " .. ACTIONS[col.opts.on_delete] end
        if col.opts.on_update then parts[#parts + 1] = "ON UPDATE " .. ACTIONS[col.opts.on_update] end
    end
    return table.concat(parts, " ")
end

M.default_sql = function(col, dialect) return default_sql(col, dialect) end
M.literal = function(v) return literal(v) end
M.ACTIONS = ACTIONS

---The named CHECK constraints of `t`: {name, body}, sorted by name.
function M.check_constraints(t, dialect)
    local q = dialect.quote
    local out = {}
    for _, cname in ipairs(t.column_order) do
        local col = t.columns[cname]
        local function add(suffix, body) out[#out + 1] = {t.name .. "_" .. cname .. "_" .. suffix, body} end
        if col.opts.check then add("check", col.opts.check) end
        if col.kind == "enum" then
            local values = {}
            for i, v in ipairs(col.values) do values[i] = literal(v) end
            add("enum", ("%s IN (%s)"):format(q(cname), table.concat(values, ", ")))
        elseif col.kind == "boolean" and dialect.types.boolean ~= "BOOLEAN" then
            add("boolean", ("%s IN (0, 1)"):format(q(cname)))
        elseif dialect.checks and dialect.checks[col.kind] then
            add(col.kind, dialect.checks[col.kind](q(cname)))
        end
    end
    for cname, body in pairs(t.opts.checks or {}) do out[#out + 1] = {t.name .. "_check_" .. cname, body} end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    return out
end

---The statements that create `t` in `dialect`: CREATE TABLE, then its
---indexes.
function M.ddl(t, dialect)
    local q = dialect.quote
    local defs, constraints = {}, {}
    for _, cname in ipairs(t.column_order) do defs[#defs + 1] = M.column_def(t, cname, dialect) end
    for _, c in ipairs(M.check_constraints(t, dialect)) do constraints[#constraints + 1] = c end
    local items = defs
    if #t.primary > 1 then
        local cols = {}
        for i, c in ipairs(t.primary) do cols[i] = q(c) end
        items[#items + 1] = ("PRIMARY KEY (%s)"):format(table.concat(cols, ", "))
    end
    for _, c in ipairs(constraints) do
        items[#items + 1] = ("CONSTRAINT %s CHECK (%s)"):format(q(c[1]), c[2])
    end
    local strict = t.opts.strict ~= false and dialect.strict ~= false
    local out = {("CREATE TABLE %s (%s)%s"):format(q(t.name), table.concat(items, ", "),
                                                  strict and dialect.strict_suffix or "")}
    -- indexes: the table's, in order, then the columns' by name
    local function index(cols, unique, where)
        local names, quoted = {}, {}
        for i, c in ipairs(cols) do names[i], quoted[i] = c, q(c) end
        out[#out + 1] = ("CREATE %sINDEX %s ON %s (%s)%s"):format(unique and "UNIQUE " or "",
            q(t.name .. "_" .. table.concat(names, "_") .. "_index"), q(t.name), table.concat(quoted, ", "),
            where and (" WHERE " .. where) or "")
    end
    for _, ix in ipairs(t.opts.indexes or {}) do
        if ix.columns then index(ix.columns, ix.unique, ix.where) else index(ix) end
    end
    for _, cname in ipairs(t.column_order) do
        if t.columns[cname].opts.index then index({cname}) end
    end
    return out
end

return M
