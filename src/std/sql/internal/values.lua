-- @std.sql's values (docs/specs/std-sql.md, "Tables", "Behavior notes"):
-- Lua values to what a column stores, and back. Writes and conditions
-- check a value against its column; reads never fail on stored data (a
-- value that does not fit passes as it is). Internal.

local json = require("@std.json")
local schema = require("@std.sql.internal.schema")

local M = {}

-- Times --------------------------------------------------------------------------------

local function civil_from_days(z)
    z = z + 719468
    local era = math.floor(z / 146097)
    local doe = z - era * 146097
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local y = yoe + era * 400
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
    local mp = math.floor((5 * doy + 2) / 153)
    local d = doy - math.floor((153 * mp + 2) / 5) + 1
    local m = mp < 10 and mp + 3 or mp - 9
    if m <= 2 then y = y + 1 end
    return y, m, d
end

local function days_from_civil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

---The fixed-width UTC text of `seconds` since the epoch.
function M.format_time(seconds)
    local ms = math.floor(seconds * 1000 + 0.5)
    local secs = math.floor(ms / 1000)
    local days = math.floor(secs / 86400)
    local rest = secs - days * 86400
    local y, m, d = civil_from_days(days)
    if y < 0 or y > 9999 then return nil end
    return ("%04d-%02d-%02dT%02d:%02d:%02d.%03dZ"):format(y, m, d, math.floor(rest / 3600),
        math.floor(rest % 3600 / 60), rest % 60, ms - secs * 1000)
end

---Seconds since the epoch of ISO 8601 text (`YYYY-MM-DD`, with a time
---`[T ]HH:MM[:SS[.fff]]` and a zone `Z` or `±HH:MM`; no zone is UTC), or
---nil.
function M.parse_time(text)
    local y, mo, d, rest = text:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)(.*)$")
    if not y then return nil end
    y, mo, d = tonumber(y), tonumber(mo), tonumber(d)
    if mo < 1 or mo > 12 or d < 1 then return nil end
    local days = ({31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31})[mo]
    if mo == 2 and (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) then days = 29 end
    if d > days then return nil end
    local h, mi, s, frac, zone = 0, 0, 0, 0, ""
    if rest ~= "" then
        local hh, mm, tail = rest:match("^[T ](%d%d):(%d%d)(.*)$")
        if not hh then return nil end
        h, mi = tonumber(hh), tonumber(mm)
        local ss, more = tail:match("^:(%d%d)(.*)$")
        if ss then
            s, tail = tonumber(ss), more
            local f, after = tail:match("^%.(%d+)(.*)$")
            if f then frac, tail = tonumber("0." .. f), after end
        end
        zone = tail
    end
    if h > 23 or mi > 59 or s > 59 then return nil end
    local offset = 0
    if zone == "Z" or zone == "" then
        offset = 0
    else
        local sign, oh, om = zone:match("^([+-])(%d%d):?(%d%d)$")
        if not sign or tonumber(oh) > 23 or tonumber(om) > 59 then return nil end
        offset = (tonumber(oh) * 3600 + tonumber(om) * 60) * (sign == "-" and -1 or 1)
    end
    return days_from_civil(y, mo, d) * 86400 + h * 3600 + mi * 60 + s + frac - offset
end

-- Writing --------------------------------------------------------------------------------

local function is_int64(v)
    local int64 = package.loaded["@std.int64"]
    return int64 and int64.is and int64.is(v)
end

local UUID = "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"

---The value `v` of `t`'s column `name` as the database stores it, or nil
---and why not. `sql.null` is NULL (nil, with `null` true). `convert`:
---the dialect's per-type writers (blob).
function M.to_db(t, name, v, convert)
    local col = t.columns[name]
    local where = t.name .. "." .. name
    if v == schema.null then return nil, nil, true end
    local kind = col.kind
    if kind == "ref" then
        local target = col.resolved or (type(col.target) ~= "string" and col.target)
        local key = target and target.columns[target.primary[1]]
        kind = key and (key.kind == "id" and "integer" or key.kind) or "integer"
    end
    if kind == "boolean" then
        if type(v) ~= "boolean" then return nil, ("%s: a boolean expected, got %s"):format(where, type(v)) end
        return v and 1 or 0
    elseif kind == "id" or kind == "integer" then
        if is_int64(v) then return v end
        if type(v) ~= "number" or v % 1 ~= 0 then return nil, ("%s: an integer expected, got %s"):format(where, tostring(v)) end
        return v
    elseif kind == "number" then
        if type(v) ~= "number" then return nil, ("%s: a number expected, got %s"):format(where, type(v)) end
        return v
    elseif kind == "text" then
        if type(v) ~= "string" then return nil, ("%s: a string expected, got %s"):format(where, type(v)) end
        return v
    elseif kind == "enum" then
        for _, allowed in ipairs(col.values) do
            if v == allowed then return v end
        end
        return nil, ("%s: one of %s expected, got %s"):format(where, table.concat(col.values, ", "), tostring(v))
    elseif kind == "uuid" then
        if type(v) ~= "string" or not v:match(UUID) then return nil, ("%s: a UUID expected"):format(where) end
        return v:lower()
    elseif kind == "time" then
        local seconds
        if type(v) == "number" then
            if v == v and v ~= math.huge and v ~= -math.huge then seconds = v end
        elseif type(v) == "string" then
            seconds = M.parse_time(v)
        else
            local datetime = package.loaded["@std.datetime"]
            if datetime and datetime.is(v) then
                local ok, ts = pcall(v.timestamp, v)
                if ok then seconds = ts end
            end
        end
        local text = seconds and M.format_time(seconds)
        if not text then return nil, ("%s: a time expected (ISO 8601 text, epoch seconds or a datetime)"):format(where) end
        return text
    elseif kind == "json" then
        if v == schema.json_null or v == json.null then return "null" end
        if v == schema.JSON_OBJECT then return "{}" end
        if v == schema.JSON_ARRAY then return "[]" end
        local ok, text = pcall(json.encode, v)
        if not ok then return nil, ("%s: not a JSON value (%s)"):format(where, tostring(text)) end
        return text
    elseif kind == "blob" then
        if type(v) ~= "string" then return nil, ("%s: a string expected, got %s"):format(where, type(v)) end
        if convert and convert.blob and convert.blob.write then return convert.blob.write(v) end
        return v
    end
    return v
end

-- Reading --------------------------------------------------------------------------------

---A row as Lua sees it: each column of `t` converted (booleans, json);
---a stored value that does not fit stays as it is.
function M.from_db(t, row)
    for name, v in pairs(row) do
        local col = t.columns[name]
        if col then
            if col.kind == "boolean" then
                if v == 1 then row[name] = true elseif v == 0 then row[name] = false end
            elseif col.kind == "json" and type(v) == "string" then
                local ok, decoded = pcall(json.decode, v)
                if ok and (decoded == nil or decoded == json.null) then row[name] = schema.json_null
                elseif ok then row[name] = decoded end
            end
        end
    end
    return row
end

return M
