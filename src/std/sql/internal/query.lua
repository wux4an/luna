-- @std.sql's queries (docs/specs/std-sql.md, "Queries"): immutable values
-- built from a table, checked as they are built (unknown columns,
-- operators and values raise, with suggestions), compiled only when a
-- database runs them. Internal.

local schema = require("@std.sql.internal.schema")

local M = {}

---The positions of the `?` of SQL `text` that are placeholders: not
---inside a string literal ('…'), a quoted name ("…", `…`, […]) or a
---comment.
function M.marks(text)
    local out, i, n = {}, 1, #text
    while i <= n do
        local c = text:sub(i, i)
        if c == "'" or c == '"' or c == "`" then
            local close = text:find(c, i + 1, true)
            while close and text:sub(close + 1, close + 1) == c do close = text:find(c, close + 2, true) end
            i = (close or n) + 1
        elseif c == "[" then
            i = (text:find("]", i + 1, true) or n) + 1
        elseif c == "-" and text:sub(i + 1, i + 1) == "-" then
            i = (text:find("\n", i + 2, true) or n) + 1
        elseif c == "/" and text:sub(i + 1, i + 1) == "*" then
            local close = text:find("*/", i + 2, true)
            i = (close and close + 2) or (n + 1)
        else
            if c == "?" then out[#out + 1] = i end
            i = i + 1
        end
    end
    return out
end

-- Raw SQL in a select list (`sql.raw("count(*) AS n")`).
local Raw = {}
Raw.__index = Raw
M.Raw = Raw

function M.raw(text)
    if type(text) ~= "string" or text == "" then error("sql.raw: SQL text expected", 2) end
    if #M.marks(text) > 0 then error("sql.raw: a select expression takes no value (?)", 2) end
    return setmetatable({text = text}, Raw)
end

-- Names ----------------------------------------------------------------------------------

-- The edit distance between two short strings.
local function distance(a, b)
    local prev = {}
    for j = 0, #b do prev[j] = j end
    for i = 1, #a do
        local cur = {[0] = i}
        for j = 1, #b do
            local cost = a:byte(i) == b:byte(j) and 0 or 1
            cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
        end
        prev = cur
    end
    return prev[#b]
end

-- " (did you mean "x"?)" for the closest of `names`, or "".
local function suggest(name, names)
    local best, best_d
    for _, n in ipairs(names) do
        local d = distance(name, n)
        if d <= math.max(2, math.floor(#n / 3)) and (not best_d or d < best_d) then best, best_d = n, d end
    end
    return best and (' (did you mean "%s"?)'):format(best) or ""
end

-- Raises (at `level`) unless `name` is a column of `t`.
local function check_column(t, name, level)
    if type(name) ~= "string" or not t.columns[name] then
        error(('sql: %s: no column "%s"%s'):format(t.name, tostring(name), suggest(tostring(name), t.column_order)), level + 1)
    end
end
M.check_column = check_column

-- Queries --------------------------------------------------------------------------------

---A query: a value built from a table; `db` runs it. `Row` is the row
---class a program declared for the table (docs/specs/std-sql.md, "Row
---types"); `__row` exists only for LuaLS.
---@class std.sql.Query<Row>: { __row: Row }
---@field table std.sql.Table
---@field groups table[] OR-ed groups of AND-ed conditions
---@field columns table? selected columns (names or raw)
---@field orders table? {column, descending}
---@field limit_n integer?
---@field offset_n integer?
---@field group_by string[]?
---@field having_sql table? {text, values}
---@field withs table? relations to load
---@field joins table?
---@field every boolean? all_rows()
local Query = {}
Query.__index = Query
M.Query = Query

local function new(t) return setmetatable({table = t, groups = {}}, Query) end

-- A copy to change: queries are immutable.
local function copy(q)
    local c = setmetatable({}, Query)
    for k, v in pairs(q) do
        if type(v) == "table" and getmetatable(v) == nil and k ~= "table" then
            local t = {}
            for i, x in pairs(v) do t[i] = x end
            c[k] = t
        else
            c[k] = v
        end
    end
    -- groups are lists of lists: copy one level more
    for i, g in ipairs(c.groups) do
        local t = {}
        for j, x in ipairs(g) do t[j] = x end
        c.groups[i] = t
    end
    return c
end

local function as_query(self)
    if getmetatable(self) == schema.Table then return new(self) end
    if getmetatable(self) ~= Query then error("sql: a query or a table expected", 3) end
    return copy(self)
end

local OPERATORS = {
    ["="] = "=", ["!="] = "<>", ["<>"] = "<>", [">"] = ">", [">="] = ">=", ["<"] = "<", ["<="] = "<=",
    ["like"] = "LIKE", ["not like"] = "NOT LIKE", ["contains"] = "contains", ["starts with"] = "starts with",
    ["ends with"] = "ends with", ["in"] = "IN", ["not in"] = "NOT IN", ["between"] = "BETWEEN",
}

---Escapes LIKE's wildcards (`%`, `_`) and the escape character (`\`).
function M.like_escape(s)
    if type(s) ~= "string" then error("sql.like_escape: a string expected", 2) end
    return (s:gsub("[\\%%_]", "\\%0"))
end

-- One condition from a key ("col", "col op", "rel.col op") and a value:
-- {column, relation, op, value}. Raises (at `level`) for what is not one.
local function condition(t, key, value, level)
    if type(key) ~= "string" then error("sql: where: keys are column names (and operators)", level + 1) end
    local name, op = key:match("^%s*([%w_%.]+)%s*(.-)%s*$")
    if not name then error(("sql: where: %q is not a column and an operator"):format(key), level + 1) end
    op = op == "" and "=" or op:lower():gsub("%s+", " ")
    if not OPERATORS[op] then
        error(("sql: where: unknown operator %q in %q (=, !=, >, >=, <, <=, like, not like, contains, "
               .. "starts with, ends with, in, not in, between)"):format(op, key), level + 1)
    end
    local relation, column = name:match("^([%w_]+)%.([%w_]+)$")
    if relation then
        local r = t.relations[relation]
        if not r then
            local names = {}
            for n in pairs(t.relations) do names[#names + 1] = n end
            error(('sql: %s: no relation "%s"%s'):format(t.name, relation, suggest(relation, names)), level + 1)
        end
        check_column(r.through and r.target or r.target, column, level + 1)
    else
        column = name
        check_column(t, column, level + 1)
    end
    if value == schema.null then
        if op ~= "=" and op ~= "!=" and op ~= "<>" then
            error(("sql: where: %q: sql.null only with = or != (IS NULL, IS NOT NULL)"):format(key), level + 1)
        end
    elseif op == "in" or op == "not in" then
        if type(value) ~= "table" then error(("sql: where: %q takes a list"):format(key), level + 1) end
        local n = 0
        for k in pairs(value) do
            if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then
                error(("sql: where: %q takes a list"):format(key), level + 1)
            end
            if k > n then n = k end
        end
        for i = 1, n do
            if value[i] == nil then error(("sql: where: %q: a hole in the list"):format(key), level + 1) end
            if value[i] == schema.null then
                error(("sql: where: %q: sql.null in a list (NOT IN with NULL matches nothing)"):format(key), level + 1)
            end
        end
    elseif op == "between" then
        if type(value) ~= "table" or value[1] == nil or value[2] == nil or value[3] ~= nil then
            error(("sql: where: %q: between takes {low, high}"):format(key), level + 1)
        end
    elseif op == "like" or op == "not like" or op == "contains" or op == "starts with" or op == "ends with" then
        if type(value) ~= "string" then error(("sql: where: %q takes a string"):format(key), level + 1) end
    elseif type(value) == "table" and getmetatable(value) == nil then
        error(("sql: where: %q takes one value"):format(key), level + 1)
    end
    return {column = column, relation = relation, op = op, value = value, key = key}
end

-- Adds conditions to the last group (a new one with `new_group`).
local function add_conditions(q, cond, values, new_group, level)
    local group
    if new_group or #q.groups == 0 then
        group = {}
        q.groups[#q.groups + 1] = group
    else
        group = q.groups[#q.groups]
    end
    if type(cond) == "string" then
        local wanted = #M.marks(cond)
        if wanted ~= values.n then
            error(("sql: where: the fragment takes %d value(s), got %d"):format(wanted, values.n), level + 1)
        end
        group[#group + 1] = {raw = cond, values = values}
        return q
    end
    if type(cond) ~= "table" then error("sql: where: a table of conditions or SQL text expected", level + 1) end
    local keys = {}
    for k in pairs(cond) do keys[#keys + 1] = k end
    if #keys == 0 then
        error("sql: where{} without a condition (a nil value leaves a key out: use sql.null for NULL)", level + 1)
    end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do group[#group + 1] = condition(q.table, k, cond[k], level + 1) end
    return q
end

---Conditions, AND-ed with the ones before: a table (the operator in the
---key) or SQL text with its values.
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:where(cond, ...)
    return add_conditions(as_query(self), cond, {n = select("#", ...), ...}, false, 2)
end

---A group of conditions OR-ed with the ones before.
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:or_where(cond, ...)
    return add_conditions(as_query(self), cond, {n = select("#", ...), ...}, true, 2)
end

---The columns (names, or `sql.raw(...)`).
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:select(...)
    local q = as_query(self)
    local cols = {}
    for i = 1, select("#", ...) do
        local c = select(i, ...)
        if getmetatable(c) ~= Raw then check_column(q.table, c, 2) end
        cols[#cols + 1] = c
    end
    if #cols == 0 then error("sql: select: columns expected", 2) end
    q.columns = cols
    return q
end

---The order: column names, "-name" descending, or a list of them.
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:order(...)
    local q = as_query(self)
    local items = {...}
    if #items == 1 and type(items[1]) == "table" then items = items[1] end
    local orders = {}
    for _, item in ipairs(items) do
        if type(item) ~= "string" then error("sql: order: column names expected", 2) end
        local desc, name = item:match("^(%-?)(.+)$")
        check_column(q.table, name, 2)
        orders[#orders + 1] = {name, desc == "-"}
    end
    if #orders == 0 then error("sql: order: columns expected", 2) end
    q.orders = orders
    return q
end

local function count_arg(n, what)
    if type(n) ~= "number" or n < 0 or n % 1 ~= 0 then
        error(("sql: %s: a whole number, 0 or more, expected"):format(what), 3)
    end
end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:limit(n)
    count_arg(n, "limit")
    local q = as_query(self)
    q.limit_n = n
    return q
end

---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:offset(n)
    count_arg(n, "offset")
    local q = as_query(self)
    q.offset_n = n
    return q
end

---GROUP BY the columns (names only).
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:group(...)
    local q = as_query(self)
    local cols = {...}
    if #cols == 0 then error("sql: group: columns expected", 2) end
    for _, c in ipairs(cols) do check_column(q.table, c, 2) end
    q.group_by = cols
    return q
end

---HAVING, SQL text with its values.
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:having(text, ...)
    if type(text) ~= "string" then error("sql: having: SQL text expected", 2) end
    local q = as_query(self)
    local values = {n = select("#", ...), ...}
    local wanted = #M.marks(text)
    if wanted ~= values.n then error(("sql: having: the text takes %d value(s), got %d"):format(wanted, values.n), 2) end
    q.having_sql = {text, values}
    return q
end

---Every row, said explicitly (update and delete need a condition or this).
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:all_rows()
    local q = as_query(self)
    q.every = true
    return q
end

local function relation_of(q, name, func, level)
    local r = q.table.relations[name]
    if not r then
        local names = {}
        for n in pairs(q.table.relations) do names[#names + 1] = n end
        table.sort(names)
        error(('sql: %s: %s has no relation "%s"%s'):format(func, q.table.name, tostring(name),
                                                          suggest(tostring(name), names)), level + 1)
    end
    return r
end

---Relations to load with the rows: names, or `{name = query}` (a query of
---the relation's table: conditions, order, per-parent limit, nested `with`).
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:with(...)
    local q = as_query(self)
    q.withs = q.withs or {}
    for i = 1, select("#", ...) do
        local arg = select(i, ...)
        if type(arg) == "string" then
            relation_of(q, arg, "with", 2)
            q.withs[arg] = true
        elseif type(arg) == "table" and getmetatable(arg) == nil then
            for name, sub in pairs(arg) do
                local r = relation_of(q, name, "with", 2)
                if sub ~= true then
                    local st = getmetatable(sub) == schema.Table and sub or (getmetatable(sub) == Query and sub.table)
                    if st ~= r.target then
                        error(("sql: with: %s takes a query of %s"):format(name, r.target.name), 2)
                    end
                    if getmetatable(sub) == schema.Table then sub = new(sub) end
                end
                q.withs[name] = sub
            end
        else
            error("sql: with: relation names or {name = query} expected", 2)
        end
    end
    return q
end

local function add_join(self, name, kind)
    local q = as_query(self)
    local r = relation_of(q, name, kind == "left" and "left_join" or "join", 3)
    if kind == "left" and r.kind ~= "belongs_to" then
        error(("sql: left_join: %s is a %s: a left_join keeps every row (use with to load it)"):format(name, r.kind), 3)
    end
    q.joins = q.joins or {}
    for _, j in ipairs(q.joins) do
        if j.name == name then error(("sql: join: %s twice"):format(name), 3) end
    end
    q.joins[#q.joins + 1] = {name = name, kind = kind}
    return q
end

---Filters by a relation: rows that have a match (INNER JOIN, or EXISTS for
---has_many); its columns are conditions ("rel.col").
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:join(name) return add_join(self, name, "inner") end

---As `join`, keeping rows without a match; conditions on its columns go
---into its ON.
---@generic Row
---@param self {__row: Row}
---@return std.sql.Query<Row>
function Query:left_join(name) return add_join(self, name, "left") end

M.new = new
M.suggest = suggest

---Keeps the keys of `input` that `allowed` lists (exact keys, operators
---included): a new table, or nil, message, "invalid" when it holds
---another key (input never reaches `where` unchecked).
function M.pick(input, allowed)
    if type(input) ~= "table" then error("bad argument #1 to 'sql.pick' (a table expected)", 2) end
    if type(allowed) ~= "table" then error("bad argument #2 to 'sql.pick' (a list of keys expected)", 2) end
    local ok = {}
    for _, k in ipairs(allowed) do ok[k] = true end
    local out, bad = {}, {}
    for k, v in pairs(input) do
        if ok[k] then out[k] = v else bad[#bad + 1] = tostring(k) end
    end
    if #bad > 0 then
        table.sort(bad)
        return nil, "sql.pick: keys not allowed: " .. table.concat(bad, ", "), "invalid"
    end
    return out
end

return M
