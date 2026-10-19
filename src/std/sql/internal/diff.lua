-- @std.sql's sync and diff (docs/specs/std-sql.md, "`sync` and `diff`"):
-- the declared tables compared with what the driver's introspection
-- describes, and the steps that make the database the schema: renames,
-- additive statements, and SQLite's 12-step rebuild for the rest. A step
-- carries its statements both ways, so `diff` writes them as a migration
-- and `sync` runs them. Internal.

local json = require("@std.json")
local schema = require("@std.sql.internal.schema")

local M = {}

---Whether `name` is a table sync never creates, changes or drops.
function M.internal(name) return name == "schema_migrations" or name:match("^sqlite_") ~= nil end

local function upper(s) return (s or ""):upper() end

-- SQL text without the spaces and parentheses around it (a stored default
-- keeps none of the ones its DDL had).
local function bare(sql)
    if sql == nil then return nil end
    sql = sql:gsub("^%s+", ""):gsub("%s+$", "")
    while sql:match("^%b()$") do sql = sql:sub(2, -2):gsub("^%s+", ""):gsub("%s+$", "") end
    return sql
end

-- Whether SQL text names `name` as an identifier (any case, any quotes).
local function mentions(sql, name)
    local pattern = "%f[%w_]" .. (name:lower():gsub("%p", "%%%0")) .. "%f[^%w_]"
    return (sql or ""):lower():find(pattern) ~= nil
end

local function set_equal(a, b)
    for k in pairs(a) do if not b[k] then return false end end
    for k in pairs(b) do if not a[k] then return false end end
    return true
end

local function fk_key(from, target, to, on_delete, on_update)
    return ("%s>%s(%s) %s %s"):format(from, target, to, upper(on_delete), upper(on_update))
end

-- The comparable shape of a declared table.
local function declared(t, dialect)
    local pk = {}
    for i, c in ipairs(t.primary) do pk[c] = i end
    local d = {columns = {}, uniques = {}, fks = {}, checks = {},
               strict = t.opts.strict ~= false and dialect.strict ~= false and dialect.strict_suffix ~= nil,
               autoincrement = false}
    for _, cname in ipairs(t.column_order) do
        local col = t.columns[cname]
        local sql_type = col.kind == "id" and dialect.types.id:match("^(%S+)") or schema.sql_type(col, dialect)
        d.columns[cname] = {type = upper(sql_type), null = col.kind == "id" or schema.nullable(t, col),
                            default = bare(schema.default_sql(col, dialect)), primary = pk[cname] or 0,
                            kind = col.kind}
        if col.opts.unique and col.kind ~= "id" then d.uniques[cname] = true end
        if col.kind == "id" and col.opts.autoincrement then d.autoincrement = true end
        if col.kind == "ref" then
            local target = col.resolved
            d.fks[fk_key(cname, target.name, target.primary[1], schema.ACTIONS[col.opts.on_delete] or "NO ACTION",
                         schema.ACTIONS[col.opts.on_update] or "NO ACTION")] = cname
        end
    end
    for _, c in ipairs(schema.check_constraints(t, dialect)) do d.checks[c[1] .. "\0" .. c[2]] = true end
    return d
end

-- The comparable shape of a stored table.
local function stored(s)
    local d = {columns = {}, uniques = {}, fks = {}, checks = {}, strict = s.strict, autoincrement = s.autoincrement}
    for _, c in ipairs(s.columns) do
        d.columns[c.name] = {type = upper(c.type), null = c.null, default = bare(c.default), primary = c.primary,
                             generated = c.generated}
    end
    for _, ix in ipairs(s.indexes) do
        if ix.origin == "u" then d.uniques[table.concat(ix.columns, ",")] = true end
    end
    for _, fk in ipairs(s.foreign_keys) do
        d.fks[fk_key(table.concat(fk.columns, ","), fk.table, table.concat(fk.to, ","), fk.on_delete,
                     fk.on_update)] = true
    end
    for _, c in ipairs(s.checks) do d.checks[c.name .. "\0" .. c.sql] = true end
    return d
end

local function same_value(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same_value(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Whether two defaults are the same: as text, or for JSON as the value
-- their literals hold (an object's keys may be written in any order).
local function same_default(want, have, kind)
    if want == have then return true end
    if kind ~= "json" or not want or not have then return false end
    local function decoded(sql)
        local body = sql:match("^'(.*)'$")
        if not body then return nil end
        local ok, v = pcall(json.decode, (body:gsub("''", "'")))
        return ok and {v} or nil
    end
    local a, b = decoded(want), decoded(have)
    return a ~= nil and b ~= nil and same_value(a[1], b[1])
end

local function column_changes(want, have)
    local out = {}
    if want.type ~= have.type then out[#out + 1] = ("type %s to %s"):format(have.type, want.type) end
    if want.null ~= have.null then out[#out + 1] = want.null and "NOT NULL to NULL" or "NULL to NOT NULL" end
    if not same_default(want.default, have.default, want.kind) then out[#out + 1] = "default" end
    if want.primary ~= have.primary then out[#out + 1] = "primary key" end
    return out
end

-- Whether ALTER TABLE ADD COLUMN gives `col` exactly as declared.
local function addable(t, col, dialect)
    if col.kind == "id" or col.opts.unique or col.opts.check or col.opts.fill ~= nil or col.opts.using then
        return false
    end
    for _, c in ipairs(t.primary) do if c == col.name then return false end end
    if col.kind == "enum" or (col.kind == "boolean" and dialect.types.boolean ~= "BOOLEAN")
        or (dialect.checks and dialect.checks[col.kind]) then
        return false
    end
    local default = schema.default_sql(col, dialect)
    if default and default:match("^%(") then return false end         -- not a constant
    if not schema.nullable(t, col) and default == nil then return false end
    if col.kind == "ref" and not schema.nullable(t, col) then return false end
    return true
end

-- `create` (a CREATE TABLE statement) with the table's name replaced.
local function renamed_create(create, quoted)
    local lower = create:lower()
    local _, e = lower:find("^%s*create%s+table%s+")
    local _, e2 = lower:find("^if%s+not%s+exists%s+", e + 1)
    local at = (e2 or e) + 1
    local first = create:sub(at, at)
    local close = ({['"'] = '"', ["["] = "]", ["`"] = "`"})[first]
    local after
    if close then
        after = create:find(close, at + 1, true)
        while close == '"' and create:sub(after + 1, after + 1) == '"' do after = create:find('"', after + 2, true) end
    else
        local _, last = create:find("^[%w_]+", at)
        after = last
    end
    return create:sub(1, at - 1) .. quoted .. create:sub(after + 1)
end

-- The views and triggers that refer to `name`, and the ones that refer to
-- those, in creation order.
local function dependents(desc, name)
    local names, chosen, out = {[name] = true}, {}, {}
    local grew = true
    while grew do
        grew = false
        for _, o in ipairs(desc.objects) do
            if not chosen[o] then
                local hit = o.kind == "trigger" and names[o.table]
                if not hit then
                    for n in pairs(names) do
                        if mentions(o.sql, n) then hit = true break end
                    end
                end
                if hit then chosen[o], names[o.name], grew = true, true, true end
            end
        end
    end
    for _, o in ipairs(desc.objects) do if chosen[o] then out[#out + 1] = o end end
    return out
end

-- SQLite's 12-step rebuild of table `name` into `create` (its CREATE TABLE)
-- and `indexes` ({name, sql}), copying `copy` ({name, expr}).
local function rebuild_sql(desc, name, create, indexes, copy, carry, q, copy_label)
    local tmp = name .. "__new"
    local out = {}
    local function add(sql, label) out[#out + 1] = {sql = sql, label = label} end
    local deps = dependents(desc, name)
    for i = #deps, 1, -1 do
        add(("DROP %s IF EXISTS %s"):format(deps[i].kind:upper(), q(deps[i].name)), "dropping the " .. deps[i].kind
            .. " " .. deps[i].name)
    end
    add(renamed_create(create, q(tmp)), "creating the new table")
    if #copy > 0 then
        local cols, exprs = {}, {}
        for i, c in ipairs(copy) do cols[i], exprs[i] = q(c.name), c.expr end
        add(("INSERT INTO %s (%s) SELECT %s FROM %s"):format(q(tmp), table.concat(cols, ", "),
            table.concat(exprs, ", "), q(name)), copy_label or "copying the rows")
    end
    if carry then
        local old, new = schema.literal(name), schema.literal(tmp)
        add(("UPDATE sqlite_sequence SET seq = max(seq, coalesce((SELECT seq FROM sqlite_sequence WHERE name = %s), 0)) "
             .. "WHERE name = %s"):format(old, new), "carrying the AUTOINCREMENT counter")
        add(("INSERT INTO sqlite_sequence (name, seq) SELECT %s, seq FROM sqlite_sequence WHERE name = %s "
             .. "AND NOT EXISTS (SELECT 1 FROM sqlite_sequence WHERE name = %s)"):format(new, old, new),
            "carrying the AUTOINCREMENT counter")
    end
    add("DROP TABLE " .. q(name), "dropping the old table")
    add(("ALTER TABLE %s RENAME TO %s"):format(q(tmp), q(name)), "renaming the new table")
    for _, ix in ipairs(indexes) do add(ix.sql, "the index " .. ix.name) end
    for _, d in ipairs(deps) do add(d.sql, "the " .. d.kind .. " " .. d.name) end
    for _, d in ipairs(deps) do
        if d.kind == "view" then add(("SELECT * FROM %s LIMIT 0"):format(q(d.name)), "the view " .. d.name) end
    end
    return out
end

-- The indexes of `t`'s DDL: {name, sql}.
local function generated_indexes(t, dialect)
    local out = {}
    local ddl = schema.ddl(t, dialect)
    for i = 2, #ddl do
        local quoted = ddl[i]:match('INDEX (%b"") ON')
        out[#out + 1] = {name = quoted:sub(2, -2):gsub('""', '"'), sql = ddl[i]}
    end
    return out
end

-- Whether an index is named as @std.sql names the table's (also under
-- the name it was renamed from).
local function ours(t, index_name)
    if not index_name:match("_index$") then return false end
    for _, name in ipairs({t.name, t.opts.renamed_from}) do
        if index_name:sub(1, #name + 1) == name .. "_" then return true end
    end
    return false
end

local function statement(sql, label) return {sql = sql, label = label} end

-- The steps that make the stored table `s` the declared `t`.
local function table_steps(t, s, desc, dialect, steps)
    local q = dialect.quote
    local want, have = declared(t, dialect), stored(s)
    local added, dropped, changes, lost, down_lost, reasons = {}, {}, {}, {}, {}, {}
    local all_addable = true
    for _, cname in ipairs(t.column_order) do
        if not have.columns[cname] then
            added[#added + 1] = cname
            if not addable(t, t.columns[cname], dialect) then all_addable = false end
            reasons[#reasons + 1] = "add " .. t.name .. "." .. cname
            down_lost[#down_lost + 1] = t.name .. "." .. cname .. " (dropped)"
        else
            local list = column_changes(want.columns[cname], have.columns[cname])
            if #list > 0 then
                changes[cname] = list
                local col = t.columns[cname]
                reasons[#reasons + 1] = t.name .. "." .. cname .. ": " .. table.concat(list, ", ")
                for _, change in ipairs(list) do
                    if change:match("^type") and not col.opts.using then
                        lost[#lost + 1] = ("%s.%s (%s)"):format(t.name, cname, change)
                        down_lost[#down_lost + 1] = ("%s.%s (type %s to %s)"):format(t.name, cname,
                            want.columns[cname].type, have.columns[cname].type)
                    elseif change == "NULL to NOT NULL" and col.opts.fill == nil and not col.opts.using then
                        lost[#lost + 1] = ("%s.%s (NULL to NOT NULL, no fill)"):format(t.name, cname)
                    end
                end
            end
        end
    end
    for _, c in ipairs(s.columns) do
        if not want.columns[c.name] then
            dropped[#dropped + 1] = c.name
            reasons[#reasons + 1] = "drop " .. t.name .. "." .. c.name
            lost[#lost + 1] = t.name .. "." .. c.name .. " (dropped)"
        end
    end
    local added_set = {}
    for _, c in ipairs(added) do added_set[c] = true end
    local fks = {}
    for key, cname in pairs(want.fks) do if not added_set[cname] then fks[key] = true end end
    local constraints = {
        {"unique columns", set_equal(want.uniques, have.uniques)},
        {"foreign keys", set_equal(fks, have.fks)},
        {"checks", set_equal(want.checks, have.checks)},
        {"STRICT", want.strict == have.strict},
        {"AUTOINCREMENT", want.autoincrement == have.autoincrement},
    }
    local same = true
    for _, c in ipairs(constraints) do
        if not c[2] then same, reasons[#reasons + 1] = false, c[1] end
    end
    local gen = generated_indexes(t, dialect)
    if #dropped > 0 or next(changes) or not all_addable or not same then
        -- the rebuild: into the declared table, and back into the stored one
        local indexes = {}
        for _, ix in ipairs(gen) do indexes[#indexes + 1] = ix end
        local stored_indexes = {}
        for _, ix in ipairs(s.indexes) do
            if ix.origin == "c" and ix.sql then
                stored_indexes[#stored_indexes + 1] = {name = ix.name, sql = ix.sql}
                if not ours(t, ix.name) then indexes[#indexes + 1] = {name = ix.name, sql = ix.sql} end
            end
        end
        local copy, back, unfilled = {}, {}, {}
        for _, cname in ipairs(t.column_order) do
            local col = t.columns[cname]
            local kept = have.columns[cname] and not have.columns[cname].generated
            if not have.columns[cname] and not want.columns[cname].null and want.columns[cname].default == nil
                and col.opts.fill == nil and not col.opts.using and col.kind ~= "id" then
                unfilled[#unfilled + 1] = t.name .. "." .. cname
            end
            if col.opts.using then
                copy[#copy + 1] = {name = cname, expr = "(" .. col.opts.using .. ")"}
            elseif kept and col.opts.fill ~= nil and want.columns[cname].null == false then
                copy[#copy + 1] = {name = cname, expr = ("coalesce(%s, %s)"):format(q(cname), schema.literal(col.opts.fill))}
            elseif kept then
                copy[#copy + 1] = {name = cname, expr = q(cname)}
            elseif col.opts.fill ~= nil then
                copy[#copy + 1] = {name = cname, expr = schema.literal(col.opts.fill)}
            end
            if kept then back[#back + 1] = {name = cname, expr = q(cname)} end
        end
        local label
        if #unfilled > 0 then
            label = ("copying the rows (%s: NOT NULL without a default, give it fill = value)"):format(
                table.concat(unfilled, ", "))
        end
        local up = rebuild_sql(desc, t.name, schema.ddl(t, dialect)[1], indexes, copy,
                               want.autoincrement and have.autoincrement, q, label)
        local down = rebuild_sql(desc, t.name, s.ddl, stored_indexes, back, want.autoincrement and have.autoincrement, q)
        steps[#steps + 1] = {table = t.name, describe = ("rebuild %s (%s)"):format(t.name, table.concat(reasons, "; ")),
                             up = up, down = down, lost = lost, down_lost = down_lost, destructive = #lost > 0,
                             rebuild = true}
        return
    end
    for _, cname in ipairs(added) do
        steps[#steps + 1] = {table = t.name, describe = ("add %s.%s"):format(t.name, cname),
            up = {statement(("ALTER TABLE %s ADD COLUMN %s"):format(q(t.name), schema.column_def(t, cname, dialect)),
                            "adding " .. cname)},
            down = {statement(("ALTER TABLE %s DROP COLUMN %s"):format(q(t.name), q(cname)), "dropping " .. cname)},
            lost = {}, down_lost = {t.name .. "." .. cname .. " (dropped)"}}
    end
    -- indexes: the declared ones (re)made, ours that are no longer declared dropped
    local seen = {}
    for _, ix in ipairs(s.indexes) do
        if ix.origin == "c" and ix.sql then
            local want_sql
            for _, g in ipairs(gen) do if g.name == ix.name then want_sql = g.sql end end
            if want_sql then
                seen[ix.name] = true
                if want_sql ~= ix.sql then
                    steps[#steps + 1] = {table = t.name, describe = "recreate index " .. ix.name,
                        up = {statement("DROP INDEX " .. q(ix.name), "dropping the index " .. ix.name),
                              statement(want_sql, "the index " .. ix.name)},
                        down = {statement("DROP INDEX " .. q(ix.name), "dropping the index " .. ix.name),
                                statement(ix.sql, "the index " .. ix.name)}, lost = {}, down_lost = {}}
                end
            elseif ours(t, ix.name) then
                steps[#steps + 1] = {table = t.name, describe = "drop index " .. ix.name,
                    up = {statement("DROP INDEX " .. q(ix.name), "dropping the index " .. ix.name)},
                    down = {statement(ix.sql, "the index " .. ix.name)}, lost = {}, down_lost = {}}
            end
        end
    end
    for _, g in ipairs(gen) do
        if not seen[g.name] then
            steps[#steps + 1] = {table = t.name, describe = "create index " .. g.name,
                up = {statement(g.sql, "the index " .. g.name)},
                down = {statement("DROP INDEX " .. q(g.name), "dropping the index " .. g.name)}, lost = {}, down_lost = {}}
        end
    end
end

local function sorted_tables(tables)
    local list = {}
    for _, t in pairs(tables) do list[#list + 1] = t end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

---The renames `renamed_from` asks for (tables, then columns): steps.
function M.renames(desc, tables, dialect)
    local q = dialect.quote
    local steps = {}
    for _, t in ipairs(sorted_tables(tables)) do
        local s = desc.tables[t.name]
        local from = t.opts.renamed_from
        if not s and from and desc.tables[from] and not tables[from] then
            steps[#steps + 1] = {table = t.name, describe = ("rename table %s to %s"):format(from, t.name),
                up = {statement(("ALTER TABLE %s RENAME TO %s"):format(q(from), q(t.name)), "renaming the table")},
                down = {statement(("ALTER TABLE %s RENAME TO %s"):format(q(t.name), q(from)), "renaming the table")},
                lost = {}, down_lost = {}}
            s = desc.tables[from]
        end
        if s then
            local have = {}
            for _, c in ipairs(s.columns) do have[c.name] = true end
            for _, cname in ipairs(t.column_order) do
                local old = t.columns[cname].opts.renamed_from
                if old and not have[cname] and have[old] and not t.columns[old] then
                    steps[#steps + 1] = {table = t.name, describe = ("rename %s.%s to %s"):format(t.name, old, cname),
                        up = {statement(("ALTER TABLE %s RENAME COLUMN %s TO %s"):format(q(t.name), q(old), q(cname)),
                                        "renaming " .. old)},
                        down = {statement(("ALTER TABLE %s RENAME COLUMN %s TO %s"):format(q(t.name), q(cname), q(old)),
                                          "renaming " .. cname)},
                        lost = {}, down_lost = {}}
                end
            end
        end
    end
    return steps
end

---The steps that make the database (`desc`, after the renames) the
---declared `tables`, dropping the tables named in `drop`.
function M.plan(desc, tables, dialect, drop)
    local q = dialect.quote
    local steps = {}
    for _, t in ipairs(sorted_tables(tables)) do
        local s = desc.tables[t.name]
        if not s then
            local up = {}
            for _, sql in ipairs(schema.ddl(t, dialect)) do up[#up + 1] = statement(sql, "creating " .. t.name) end
            steps[#steps + 1] = {table = t.name, describe = "create table " .. t.name, up = up,
                                 down = {statement("DROP TABLE " .. q(t.name), "dropping " .. t.name)},
                                 lost = {}, down_lost = {t.name .. " (dropped table)"}}
        else
            table_steps(t, s, desc, dialect, steps)
        end
    end
    for _, name in ipairs(drop or {}) do
        local s = desc.tables[name]
        if s then
            local down = {statement(s.ddl, "creating " .. name)}
            for _, ix in ipairs(s.indexes) do
                if ix.origin == "c" and ix.sql then down[#down + 1] = statement(ix.sql, "the index " .. ix.name) end
            end
            steps[#steps + 1] = {table = name, describe = "drop table " .. name,
                                 up = {statement("DROP TABLE " .. q(name), "dropping " .. name)}, down = down,
                                 lost = {name .. " (dropped table)"}, down_lost = {}, destructive = true, rebuild = true}
        end
    end
    return steps
end

-- Runs statements on `conn`: true, or nil and a message naming the step.
local function run(conn, step, statements, func)
    for _, st in ipairs(statements) do
        local ok, r, m, c, d = pcall(conn.exec, conn, st.sql)
        if not ok then
            if type(r) == "table" then m, c, d = r[1], r[2], r[3] else m, c = tostring(r), "invalid" end
        end
        if not ok or r == nil then
            return nil, ("sql.%s: %s: %s: %s"):format(func, step.table, st.label, tostring(m)), c, d
        end
    end
    return true
end

local function fk_failure(conn, dialect, func)
    if not dialect.foreign_key_check then return true end
    local bad = conn:all(dialect.foreign_key_check)
    if bad and #bad > 0 then
        return nil, ("sql.%s: %s: a foreign key has no row to refer to"):format(func, tostring(bad[1].table)),
               "constraint", "foreign_key"
    end
    return true
end

---Makes the database the schema on `conn` (inside a transaction): the
---report {applied, pending, lost}, or nil, message, code, detail.
function M.sync(conn, tables, dialect, opts)
    local report = {applied = {}, pending = {}, lost = {}}
    local desc = dialect.introspect(conn)
    local renames = M.renames(desc, tables, dialect)
    for _, step in ipairs(renames) do
        local ok, m, c, d = run(conn, step, step.up, "sync")
        if not ok then return nil, m, c, d end
        report.applied[#report.applied + 1] = step.describe
    end
    if #renames > 0 then desc = dialect.introspect(conn) end
    local rebuilt = false
    for _, step in ipairs(M.plan(desc, tables, dialect, opts.drop)) do
        if step.destructive and not opts.destructive then
            report.pending[#report.pending + 1] = step.describe
        else
            local ok, m, c, d = run(conn, step, step.up, "sync")
            if not ok then return nil, m, c, d end
            report.applied[#report.applied + 1] = step.describe
            rebuilt = rebuilt or step.rebuild
        end
        for _, item in ipairs(step.lost) do report.lost[#report.lost + 1] = item end
    end
    if rebuilt then
        local ok, m, c, d = fk_failure(conn, dialect, "sync")
        if not ok then return nil, m, c, d end
    end
    return report
end

-- A Lua long string of `text` (its level chosen so the text cannot end it).
local function long_string(text)
    local level = 1
    while text:find("]" .. ("="):rep(level) .. "]", 1, true) do level = level + 1 end
    local eq = ("="):rep(level)
    return "[" .. eq .. "[\n" .. text .. "]" .. eq .. "]"
end

local function section(steps, side, lost_key)
    local lines = {}
    for _, step in ipairs(steps) do
        lines[#lines + 1] = "-- " .. (side == "down" and "undo: " or "") .. step.describe
        for _, item in ipairs(step[lost_key]) do lines[#lines + 1] = "-- DESTRUCTIVE: " .. item end
        for _, st in ipairs(step[side]) do lines[#lines + 1] = st.sql .. ";" end
        lines[#lines + 1] = ""
    end
    return table.concat(lines, "\n")
end

---The text of a migration (`return {up = …, down = …}`) that makes the
---database the schema; run on `conn` inside a transaction its caller
---rolls back (the renames are applied to describe what follows them).
---nil, message, code when nothing differs.
function M.text(conn, tables, dialect, name, drop)
    local desc = dialect.introspect(conn)
    local renames = M.renames(desc, tables, dialect)
    for _, step in ipairs(renames) do
        local ok, m, c, d = run(conn, step, step.up, "diff")
        if not ok then return nil, m, c, d end
    end
    if #renames > 0 then desc = dialect.introspect(conn) end
    local steps = {}
    for _, step in ipairs(renames) do steps[#steps + 1] = step end
    local fk = false
    for _, step in ipairs(M.plan(desc, tables, dialect, drop)) do
        steps[#steps + 1] = step
        fk = fk or step.rebuild
    end
    if #steps == 0 then return nil, "sql.diff: the database already matches the schema", "invalid" end
    local reversed = {}
    for i = #steps, 1, -1 do reversed[#reversed + 1] = steps[i] end
    local out = {
        "-- " .. name .. ": written by sql.diff from the schema. Review it before applying:",
        "-- the steps marked DESTRUCTIVE lose data.",
        "return {",
    }
    if fk then out[#out + 1] = "    foreign_keys = false," end
    out[#out + 1] = "    up = " .. long_string(section(steps, "up", "lost")) .. ","
    out[#out + 1] = "    down = " .. long_string(section(reversed, "down", "down_lost")) .. ","
    out[#out + 1] = "}"
    return table.concat(out, "\n") .. "\n"
end

return M
