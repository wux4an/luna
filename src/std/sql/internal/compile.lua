-- @std.sql's compiler (docs/specs/std-sql.md, "Queries"): a query to SQL
-- text and its values, in a dialect. Values are always bound; names come
-- from declarations and are quoted by the dialect. Internal.

local query = require("@std.sql.internal.query")
local schema = require("@std.sql.internal.schema")

local M = {}

-- The compilation's state: the dialect, the text pieces and the values.
local function new_state(dialect, opts)
    return {dialect = dialect, values = {}, n = 0, opts = opts or {}}
end

local function bind(st, value)
    st.n = st.n + 1
    st.values[st.n] = value
    return st.dialect.placeholder(st.n)
end

-- A raw fragment: its `?` become the dialect's placeholders.
local function fragment(st, text, values)
    local i = 0
    return (text:gsub("%?", function()
        i = i + 1
        return bind(st, values[i])
    end))
end

local function column_ref(st, t, name, qualified)
    local q = st.dialect.quote
    if qualified then return q(t) .. "." .. q(name) end
    return q(name)
end

-- Raises when a hidden column is used and the protection is on.
local function check_hidden(st, t, name, where)
    local col = t.columns[name]
    if col and col.opts.hidden and st.opts.hidden ~= false then
        error(("sql: %s.%s is hidden: not in %s (protect = {hidden = false} allows it)"):format(t.name, name, where), 4)
    end
end

local function condition_sql(st, t, c, qualified)
    local ref = column_ref(st, t.name, c.column, qualified)
    check_hidden(st, t, c.column, "conditions")
    local op, v = c.op, c.value
    if v == schema.null then return ref .. (op == "=" and " IS NULL" or " IS NOT NULL") end
    if op == "IN" or op == "in" or op == "not in" then
        if #v == 0 then return op == "in" and "1 = 0" or "1 = 1" end
        local marks = {}
        for i = 1, #v do marks[i] = bind(st, st.convert(t, c.column, v[i])) end
        return ("%s %s (%s)"):format(ref, op == "in" and "IN" or "NOT IN", table.concat(marks, ", "))
    end
    if op == "between" then
        return ("%s BETWEEN %s AND %s"):format(ref, bind(st, st.convert(t, c.column, v[1])),
                                              bind(st, st.convert(t, c.column, v[2])))
    end
    if op == "contains" or op == "starts with" or op == "ends with" then
        local e = query.like_escape(v)
        local pattern = op == "contains" and ("%" .. e .. "%") or op == "starts with" and (e .. "%") or ("%" .. e)
        return ("%s LIKE %s ESCAPE '\\'"):format(ref, bind(st, pattern))
    end
    if op == "like" or op == "not like" then
        return ("%s %s %s ESCAPE '\\'"):format(ref, op == "like" and "LIKE" or "NOT LIKE", bind(st, v))
    end
    local sqlop = ({["="] = "=", ["!="] = "<>", ["<>"] = "<>"})[op] or op
    return ("%s %s %s"):format(ref, sqlop, bind(st, st.convert(t, c.column, v)))
end

-- The WHERE clause's body, or nil.
function M.where(st, q, qualified)
    if #q.groups == 0 then return nil end
    local groups = {}
    for _, g in ipairs(q.groups) do
        local parts = {}
        for _, c in ipairs(g) do
            if c.raw then
                parts[#parts + 1] = fragment(st, c.raw, c.values)
            elseif not c.relation then
                parts[#parts + 1] = condition_sql(st, q.table, c, qualified)
            end
        end
        if #parts > 0 then groups[#groups + 1] = table.concat(parts, " AND ") end
    end
    if #groups == 0 then return nil end
    if #groups == 1 then return groups[1] end
    for i, g in ipairs(groups) do groups[i] = "(" .. g .. ")" end
    return table.concat(groups, " OR ")
end

-- The selected columns: given, or every column but hidden ones.
local function select_list(st, q)
    local t = q.table
    local out = {}
    if q.columns then
        for _, c in ipairs(q.columns) do
            if getmetatable(c) == query.Raw then out[#out + 1] = c.text
            else out[#out + 1] = st.dialect.quote(c) end
        end
    else
        for _, name in ipairs(t.column_order) do
            if not t.columns[name].opts.hidden then out[#out + 1] = st.dialect.quote(name) end
        end
    end
    return table.concat(out, ", ")
end

local function tail(st, q)
    local parts = {}
    local dq = st.dialect.quote
    if q.group_by then
        local cols = {}
        for i, c in ipairs(q.group_by) do cols[i] = dq(c) end
        parts[#parts + 1] = "GROUP BY " .. table.concat(cols, ", ")
    end
    if q.having_sql then parts[#parts + 1] = "HAVING " .. fragment(st, q.having_sql[1], q.having_sql[2]) end
    if q.orders then
        local items = {}
        for i, o in ipairs(q.orders) do
            check_hidden(st, q.table, o[1], "orders")
            items[i] = dq(o[1]) .. (o[2] and " DESC" or "")
        end
        parts[#parts + 1] = "ORDER BY " .. table.concat(items, ", ")
    end
    if q.limit_n or q.offset_n then
        if st.dialect.limit then
            parts[#parts + 1] = st.dialect.limit(q.limit_n, q.offset_n)
        else
            parts[#parts + 1] = ("LIMIT %d"):format(q.limit_n or -1)
            if q.offset_n then parts[#parts + 1] = ("OFFSET %d"):format(q.offset_n) end
        end
    end
    return parts
end

-- Values as conditions bind them: converted by column (values.lua sets
-- this; identity until then).
M.convert = function(_, _, v) return v end

---SELECT text and values of `q` in `dialect`. Options: `hidden` (false:
---hidden columns allowed in conditions and orders).
function M.select(q, dialect, opts)
    local st = new_state(dialect, opts)
    st.convert = M.convert
    local parts = {("SELECT %s FROM %s"):format(select_list(st, q), dialect.quote(q.table.name))}
    local where = M.where(st, q, false)
    if where then parts[#parts + 1] = "WHERE " .. where end
    for _, p in ipairs(tail(st, q)) do parts[#parts + 1] = p end
    st.values.n = st.n
    return table.concat(parts, " "), st.values
end

---SELECT count(*): the rows of `q` (its limit and offset too with
---`page`).
function M.count(q, dialect, opts, page)
    local st = new_state(dialect, opts)
    st.convert = M.convert
    local inner = q.group_by or (page and (q.limit_n or q.offset_n))
    local text
    if inner then
        local parts = {("SELECT 1 FROM %s"):format(dialect.quote(q.table.name))}
        local where = M.where(st, q, false)
        if where then parts[#parts + 1] = "WHERE " .. where end
        local saved_orders = q.orders
        if not page then q = setmetatable({}, {__index = q}); q.limit_n, q.offset_n = nil, nil end
        for _, p in ipairs(tail(st, q)) do parts[#parts + 1] = p end
        q.orders = saved_orders
        text = ("SELECT count(*) AS n FROM (%s)"):format(table.concat(parts, " "))
    else
        local parts = {("SELECT count(*) AS n FROM %s"):format(dialect.quote(q.table.name))}
        local where = M.where(st, q, false)
        if where then parts[#parts + 1] = "WHERE " .. where end
        text = table.concat(parts, " ")
    end
    st.values.n = st.n
    return text, st.values
end

M.new_state = new_state
M.bind = bind
M.fragment = fragment

return M
