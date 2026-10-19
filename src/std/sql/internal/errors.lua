-- @std.sql's explained errors (docs/specs/std-sql.md, "Errors that
-- explain"): a driver's constraint failure turned into a message that
-- names tables, columns and constraints, never values; the values go
-- apart (hidden columns left out). Best effort: what the driver reports,
-- plus one query per reference for a foreign key. Internal.

local M = {}

-- The non-hidden values of `row` for `columns` (a list of names).
local function values_of(t, row, columns)
    local out = {}
    for _, c in ipairs(columns) do
        local col = t.columns[c]
        if col and not col.opts.hidden and row and row[c] ~= nil then out[c] = row[c] end
    end
    return next(out) and out or nil
end

-- The columns a SQLite message names after "failed: " ("users.a, users.b").
local function named_columns(t, message)
    local list = message:match("failed: (.+)$")
    local cols = {}
    if list then
        for item in list:gmatch("[^,]+") do
            local tname, cname = item:match("^%s*([%w_]+)%.([%w_]+)%s*$")
            if tname == t.name and t.columns[cname] then cols[#cols + 1] = cname end
        end
    end
    return cols
end

local CHECKS = {
    enum = function(t, c) return ("%s.%s must be one of %s"):format(t.name, c, table.concat(t.columns[c].values, ", ")) end,
    boolean = function(t, c) return ("%s.%s must be a boolean"):format(t.name, c) end,
    json = function(t, c) return ("%s.%s must be JSON"):format(t.name, c) end,
    uuid = function(t, c) return ("%s.%s must be a UUID"):format(t.name, c) end,
    time = function(t, c) return ("%s.%s must be a time (YYYY-MM-DDTHH:MM:SS.sssZ)"):format(t.name, c) end,
}

---The explanation of a driver failure while writing `row` into `t`:
---message, code, detail, values. `conn` answers the foreign key's
---question (which reference has no row).
function M.explain(t, row, message, code, detail, conn, dialect)
    if code ~= "constraint" then return message, code, detail end
    local q = dialect.quote
    if detail == "unique" or detail == "primary_key" or detail == "not_null" then
        local cols = named_columns(t, message)
        if #cols == 0 then return message, code, detail end
        local names = {}
        for i, c in ipairs(cols) do names[i] = t.name .. "." .. c end
        local text
        if detail == "not_null" then
            text = ("%s is NOT NULL: give it a value, or declare it null = true"):format(names[1])
        elseif #cols == 1 then
            text = ("%s must be unique: a row with this value exists"):format(names[1])
        else
            text = ("(%s) must be unique together: a row with these values exists"):format(table.concat(names, ", "))
        end
        return text, code, detail, values_of(t, row, cols)
    end
    if detail == "check" then
        local name = message:match("CHECK constraint failed: ([%w_]+)")
        if name then
            local tcheck = name:match("^" .. t.name .. "_check_([%w_]+)$")
            if tcheck and t.opts.checks and t.opts.checks[tcheck] then
                return ("%s failed %s (%s)"):format(t.name, name, t.opts.checks[tcheck]), code, detail
            end
            local column, suffix = name:match("^" .. t.name .. "_([%w_]+)_(%a+)$")
            if column and t.columns[column] then
                if suffix == "check" and t.columns[column].opts.check then
                    return ("%s.%s failed %s (%s)"):format(t.name, column, name, t.columns[column].opts.check), code,
                           detail, values_of(t, row, {column})
                elseif CHECKS[suffix] then
                    return CHECKS[suffix](t, column), code, detail, values_of(t, row, {column})
                end
            end
        end
        return message, code, detail
    end
    if detail == "foreign_key" and row and conn then
        -- the driver names nothing: find the reference without a row
        for _, cname in ipairs(t.column_order) do
            local col = t.columns[cname]
            local v = row[cname]
            if col.kind == "ref" and v ~= nil and col.resolved then
                local target = col.resolved
                local key = target.primary[1]
                local rows = conn:all(("SELECT 1 AS found FROM %s WHERE %s = %s LIMIT 1"):format(
                    q(target.name), q(key), dialect.placeholder(1)), {v, n = 1})
                if rows and #rows == 0 then
                    return ("%s.%s refers to %s.%s: no such row"):format(t.name, cname, target.name, key), code,
                           detail, values_of(t, row, {cname})
                end
            end
        end
        return ("%s: a foreign key has no row to refer to"):format(t.name), code, detail
    end
    return message, code, detail
end

return M
