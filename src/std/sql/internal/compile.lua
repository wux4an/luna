-- @std.sql's compiler (docs/specs/std-sql.md, "Queries", "Relations"): a
-- query to SQL text and its values, in a dialect. Values are always
-- bound, in the order their placeholders appear; names come from
-- declarations and are quoted by the dialect. Internal.

local query = require("@std.sql.internal.query")
local schema = require("@std.sql.internal.schema")

local M = {}

-- Values as conditions bind them: converted by column (sql.lua sets it).
M.convert = function(_, _, v) return v end

local function new_state(dialect, opts)
    return {dialect = dialect, values = {}, n = 0, opts = opts or {}, convert = M.convert}
end

-- The column each bound value is for, by values table (weak keys): what a
-- log names, and hides for hidden columns.
M.tags = setmetatable({}, {__mode = "k"})

---Tags value `i` of `vals` as `t`'s column `column`.
function M.tag(vals, i, t, column)
    local tags = M.tags[vals]
    if not tags then
        tags = {}
        M.tags[vals] = tags
    end
    local col = t.columns[column]
    tags[i] = {name = t.name .. "." .. column, hidden = col ~= nil and col.opts.hidden == true}
end

local function bind(st, value, t, column)
    st.n = st.n + 1
    st.values[st.n] = value
    if t then M.tag(st.values, st.n, t, column) end
    return st.dialect.placeholder(st.n)
end

-- A raw fragment: its placeholders (not a `?` inside a literal) become
-- the dialect's.
local function fragment(st, text, values)
    local out, from = {}, 1
    for i, at in ipairs(query.marks(text)) do
        out[#out + 1] = text:sub(from, at - 1)
        out[#out + 1] = bind(st, values[i])
        from = at + 1
    end
    out[#out + 1] = text:sub(from)
    return table.concat(out)
end

-- Raises when a hidden column is used and the protection is on.
local function check_hidden(st, t, name, where)
    local col = t.columns[name]
    if col and col.opts.hidden and st.opts.hidden ~= false then
        error(("sql: %s.%s is hidden: not in %s (protect = {hidden = false} allows it)"):format(t.name, name, where), 5)
    end
end

-- `alias.column`, or the column alone.
local function ref(st, alias, name)
    local q = st.dialect.quote
    if alias then return q(alias) .. "." .. q(name) end
    return q(name)
end

-- One condition on `t`'s column, referred to through `alias`.
local function condition_sql(st, t, c, alias)
    local r = ref(st, alias, c.column)
    check_hidden(st, t, c.column, "conditions")
    local op, v = c.op, c.value
    if v == schema.null then return r .. (op == "=" and " IS NULL" or " IS NOT NULL") end
    if op == "in" or op == "not in" then
        if #v == 0 then return op == "in" and "1 = 0" or "1 = 1" end
        local marks = {}
        for i = 1, #v do marks[i] = bind(st, st.convert(t, c.column, v[i]), t, c.column) end
        return ("%s %s (%s)"):format(r, op == "in" and "IN" or "NOT IN", table.concat(marks, ", "))
    end
    if op == "between" then
        return ("%s BETWEEN %s AND %s"):format(r, bind(st, st.convert(t, c.column, v[1]), t, c.column),
                                              bind(st, st.convert(t, c.column, v[2]), t, c.column))
    end
    if op == "contains" or op == "starts with" or op == "ends with" then
        local e = query.like_escape(v)
        local pattern = op == "contains" and ("%" .. e .. "%") or op == "starts with" and (e .. "%") or ("%" .. e)
        return ("%s LIKE %s %s"):format(r, bind(st, pattern, t, c.column), st.dialect.like_escape)
    end
    if op == "like" or op == "not like" then
        return ("%s %s %s %s"):format(r, op == "like" and "LIKE" or "NOT LIKE", bind(st, v, t, c.column), st.dialect.like_escape)
    end
    local sqlop = ({["="] = "=", ["!="] = "<>", ["<>"] = "<>"})[op] or op
    return ("%s %s %s"):format(r, sqlop, bind(st, st.convert(t, c.column, v), t, c.column))
end

-- Joins ----------------------------------------------------------------------------------

-- The query's joins by relation name, with the conditions each one owns:
-- a left join's go into its ON, a has_many's into its EXISTS (those can
-- only be in a query with one group of conditions).
local function plan_joins(q)
    local joins = {owned = {}}
    for _, j in ipairs(q.joins or {}) do
        joins[j.name] = {name = j.name, kind = j.kind, relation = q.table.relations[j.name], conds = {}}
    end
    for _, g in ipairs(q.groups) do
        for _, c in ipairs(g) do
            if c.relation then
                local j = joins[c.relation]
                if not j then
                    error(("sql: %s: a condition on %s needs :join(%q) or :left_join(%q)"):format(
                        q.table.name, c.relation, c.relation, c.relation), 4)
                end
                local owned = j.kind == "left" or j.relation.kind ~= "belongs_to"
                if owned then
                    if #q.groups > 1 then
                        error(("sql: %s: conditions on %s cannot be in an or_where"):format(q.table.name, c.relation), 4)
                    end
                    j.conds[#j.conds + 1] = c
                end
                joins.owned[c] = owned
            end
        end
    end
    return joins
end

-- How a joined relation meets the main table.
local function on_sql(st, q, j)
    local r = j.relation
    local main, target = q.table, r.target
    if r.kind == "belongs_to" then
        return ("%s = %s"):format(ref(st, j.name, target.primary[1]), ref(st, main.name, r.key))
    end
    return ("%s = %s"):format(ref(st, j.name, r.key), ref(st, main.name, main.primary[1]))
end

local function owned_conditions(st, j)
    local parts = {}
    for _, c in ipairs(j.conds) do parts[#parts + 1] = condition_sql(st, j.relation.target, c, j.name) end
    return parts
end

-- FROM main [JOIN …] (has_many joins are EXISTS in the WHERE).
local function from_sql(st, q, joins)
    local dq = st.dialect.quote
    local text = "FROM " .. dq(q.table.name)
    for _, jdecl in ipairs(q.joins or {}) do
        local j = joins[jdecl.name]
        local r = j.relation
        if r.kind == "belongs_to" then
            local on = {on_sql(st, q, j)}
            if j.kind == "left" then
                for _, p in ipairs(owned_conditions(st, j)) do on[#on + 1] = p end
            end
            text = text .. (" %sJOIN %s AS %s ON %s"):format(j.kind == "left" and "LEFT " or "",
                dq(r.target.name), dq(j.name), table.concat(on, " AND "))
        end
    end
    return text
end

-- EXISTS (…) for a has_many join, with its conditions.
local function exists_sql(st, q, j)
    local dq = st.dialect.quote
    local r = j.relation
    local main = q.table
    local conds, text = {}, nil
    if r.through then
        text = ("SELECT 1 FROM %s JOIN %s AS %s ON %s = %s"):format(dq(r.through.name), dq(r.target.name), dq(j.name),
            ref(st, j.name, r.target.primary[1]), ref(st, r.through.name, r.to))
        conds[1] = ("%s = %s"):format(ref(st, r.through.name, r.from), ref(st, main.name, main.primary[1]))
    else
        text = ("SELECT 1 FROM %s AS %s"):format(dq(r.target.name), dq(j.name))
        conds[1] = on_sql(st, q, j)
    end
    for _, p in ipairs(owned_conditions(st, j)) do conds[#conds + 1] = p end
    return ("EXISTS (%s WHERE %s)"):format(text, table.concat(conds, " AND "))
end

-- The WHERE clause's body, or nil. `alias`: the main table's name when
-- columns are qualified.
local function where_sql(st, q, joins, alias)
    local groups = {}
    for _, g in ipairs(q.groups) do
        local parts = {}
        for _, c in ipairs(g) do
            if c.raw then
                parts[#parts + 1] = fragment(st, c.raw, c.values)
            elseif not c.relation then
                parts[#parts + 1] = condition_sql(st, q.table, c, alias)
            elseif not joins.owned[c] then
                parts[#parts + 1] = condition_sql(st, joins[c.relation].relation.target, c, c.relation)
            end
        end
        if #parts > 0 then groups[#groups + 1] = table.concat(parts, " AND ") end
    end
    local body
    if #groups == 1 then
        body = groups[1]
    elseif #groups > 1 then
        for i, g in ipairs(groups) do groups[i] = "(" .. g .. ")" end
        body = table.concat(groups, " OR ")
    end
    local all = {}
    if body then all[1] = (#groups > 1 and q.joins) and ("(" .. body .. ")") or body end
    for _, jdecl in ipairs(q.joins or {}) do
        local j = joins[jdecl.name]
        if j.relation.kind ~= "belongs_to" then all[#all + 1] = exists_sql(st, q, j) end
    end
    if #all == 0 then return nil end
    return table.concat(all, " AND ")
end

-- The selected columns: given, or every column but hidden ones.
local function select_list(st, q, alias)
    local t = q.table
    local out = {}
    if q.columns then
        for _, c in ipairs(q.columns) do
            if getmetatable(c) == query.Raw then out[#out + 1] = c.text
            else out[#out + 1] = ref(st, alias, c) end
        end
    else
        for _, name in ipairs(t.column_order) do
            if not t.columns[name].opts.hidden then out[#out + 1] = ref(st, alias, name) end
        end
    end
    return table.concat(out, ", ")
end

local function order_sql(st, q, alias)
    if not q.orders then return nil end
    local items = {}
    for i, o in ipairs(q.orders) do
        check_hidden(st, q.table, o[1], "orders")
        items[i] = ref(st, alias, o[1]) .. (o[2] and " DESC" or "")
    end
    return "ORDER BY " .. table.concat(items, ", ")
end

local function limit_sql(st, limit_n, offset_n)
    if not limit_n and not offset_n then return nil end
    if st.dialect.limit then return st.dialect.limit(limit_n, offset_n) end
    local parts = {}
    if limit_n then parts[#parts + 1] = ("LIMIT %d"):format(limit_n) end
    if offset_n then parts[#parts + 1] = ("OFFSET %d"):format(offset_n) end
    return table.concat(parts, " ")
end

local function group_sql(st, q, alias)
    if not q.group_by then return nil end
    local g = {}
    for i, c in ipairs(q.group_by) do
        check_hidden(st, q.table, c, "groups")
        g[i] = ref(st, alias, c)
    end
    local text = "GROUP BY " .. table.concat(g, ", ")
    if q.having_sql then text = text .. " HAVING " .. fragment(st, q.having_sql[1], q.having_sql[2]) end
    return text
end

---SELECT text and values of `q` in `dialect`. Options: `hidden` (false:
---hidden columns allowed in conditions and orders); for loading
---relations: `carry` ({through, from, to, keys}: the joining table's
---`from` carried as `__sql_from`, restricted to `keys`), `restrict`
---({column, keys}: AND column IN keys) and `window`
---({partition = column}: `limit`/`offset` apply per partition).
function M.select(q, dialect, opts)
    opts = opts or {}
    local st = new_state(dialect, opts)
    local dq = dialect.quote
    local joins = plan_joins(q)
    local carry, window = opts.carry, opts.window
    local alias = ((q.joins and #q.joins > 0) or carry) and q.table.name or nil
    local cols = select_list(st, q, alias)
    if carry then cols = cols .. (", %s AS %s"):format(ref(st, carry.through.name, carry.from), dq("__sql_from")) end
    local from = from_sql(st, q, joins)
    if carry then
        from = from .. (" JOIN %s ON %s = %s"):format(dq(carry.through.name), ref(st, carry.through.name, carry.to),
                                                     ref(st, q.table.name, q.table.primary[1]))
    end
    local where = where_sql(st, q, joins, alias)
    local restrict = opts.restrict
    if carry then restrict = {table = carry.through.name, column = carry.from, keys = carry.keys} end
    if restrict then
        local marks = {}
        for i, k in ipairs(restrict.keys) do marks[i] = bind(st, k) end
        local cond = ("%s IN (%s)"):format(ref(st, restrict.table or alias, restrict.column), table.concat(marks, ", "))
        where = where and ("(" .. where .. ") AND " .. cond) or cond
    end
    local group = group_sql(st, q, alias)
    local order = order_sql(st, q, alias)
    if window and (q.limit_n or q.offset_n) then
        -- per partition: number the rows in their order, keep the slice
        local partition = carry and ref(st, carry.through.name, carry.from) or ref(st, alias, window.partition)
        local within = order or ("ORDER BY " .. ref(st, alias, q.table.primary[1]))
        local text = {("SELECT * FROM (SELECT %s, ROW_NUMBER() OVER (PARTITION BY %s %s) AS %s %s"):format(
            cols, partition, within, dq("__sql_n"), from)}
        if where then text[#text + 1] = "WHERE " .. where end
        local low = q.offset_n or 0
        text[#text + 1] = (") WHERE %s > %d"):format(dq("__sql_n"), low)
        if q.limit_n then text[#text + 1] = ("AND %s <= %d"):format(dq("__sql_n"), low + q.limit_n) end
        text[#text + 1] = "ORDER BY " .. dq("__sql_n")
        st.values.n = st.n
        return table.concat(text, " "), st.values
    end
    local text = {("SELECT %s %s"):format(cols, from)}
    if where then text[#text + 1] = "WHERE " .. where end
    if group then text[#text + 1] = group end
    if order then text[#text + 1] = order end
    if not window then
        local limit = limit_sql(st, q.limit_n, q.offset_n)
        if limit then text[#text + 1] = limit end
    end
    st.values.n = st.n
    return table.concat(text, " "), st.values
end

---SELECT count(*) AS n: the rows of `q` (its limit and offset too with
---`page`).
function M.count(q, dialect, opts, page)
    local st = new_state(dialect, opts)
    local joins = plan_joins(q)
    local alias = (q.joins and #q.joins > 0) and q.table.name or nil
    local from = from_sql(st, q, joins)
    local where = where_sql(st, q, joins, alias)
    local text
    if q.group_by or (page and (q.limit_n or q.offset_n)) then
        local parts = {"SELECT 1 " .. from}
        if where then parts[#parts + 1] = "WHERE " .. where end
        local group = group_sql(st, q, alias)
        if group then parts[#parts + 1] = group end
        if page then
            local limit = limit_sql(st, q.limit_n, q.offset_n)
            if limit then parts[#parts + 1] = limit end
        end
        text = ("SELECT count(*) AS n FROM (%s)"):format(table.concat(parts, " "))
    else
        text = "SELECT count(*) AS n " .. from
        if where then text = text .. " WHERE " .. where end
    end
    st.values.n = st.n
    return text, st.values
end

---The WHERE body of `q` alone (update, delete), or nil; a query with
---joins, a limit, an offset or an order is a key IN (SELECT key …).
function M.where(st, q)
    if (q.joins and #q.joins > 0) or q.limit_n or q.offset_n or q.orders then
        local pk = q.table.primary
        if #pk ~= 1 then
            error(("sql: %s: a join, limit or order in an update or delete needs a single-column key"):format(q.table.name), 4)
        end
        local keys = setmetatable({}, {__index = q})
        keys.columns = {pk[1]}
        local joins = plan_joins(keys)
        local alias = (q.joins and #q.joins > 0) and q.table.name or nil
        local text = {("SELECT %s %s"):format(ref(st, alias, pk[1]), from_sql(st, keys, joins))}
        local w = where_sql(st, keys, joins, alias)
        if w then text[#text + 1] = "WHERE " .. w end
        local order = order_sql(st, keys, alias)
        if order then text[#text + 1] = order end
        local limit = limit_sql(st, q.limit_n, q.offset_n)
        if limit then text[#text + 1] = limit end
        return ("%s IN (%s)"):format(st.dialect.quote(pk[1]), table.concat(text, " "))
    end
    return where_sql(st, q, plan_joins(q), nil)
end

M.new_state = new_state
M.bind = bind

return M
