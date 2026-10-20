-- @std.toml: TOML 1.1 (docs/specs/std-toml.md, std-toml-encode.md).
-- tomlc17 decodes (the native core src/std/toml/native.c,
-- @std.toml.native); writing, dates and the array mark are here.
local core = require("@std.toml.native")
local int64 = require("@std.int64")

---@class std.toml
local toml = {}

--- Metatable of every decoded array, so an empty array (`[]`) can be told
--- apart from an empty table (`{}`). It is also a function that marks a
--- table (or a new one) as an array for `encode`.
---
--- ```lua
--- local v = toml.decode("a = []")
--- assert(getmetatable(v.a) == toml.array)
--- toml.encode({tags = toml.array()})   --> 'tags = []\n'
--- ```
---@class std.toml.array_marker
---@overload fun(t?: table): table

---@type std.toml.array_marker
toml.array = core.array
setmetatable(toml.array, {__call = function(_, t)
    if t == nil then t = {} end
    if type(t) ~= "table" then
        error(("bad argument #1 to 'array' (table expected, got %s)"):format(type(t)), 2)
    end
    local mt = getmetatable(t)
    if mt ~= nil and mt ~= toml.array then error("toml.array: the table already has a metatable", 2) end
    return setmetatable(t, toml.array)
end})

--- Decodes a TOML document. Tables and inline tables become tables, arrays
--- become tables marked with `toml.array`, integers become numbers (beyond
--- ±2^53, `@std.int64` values), floats numbers, and dates and times
--- RFC 3339 strings. Invalid documents return `nil`, a message with the
--- line and the code `"invalid"`.
---
--- ```lua
--- local config, err = toml.decode('[package]\nname = "hello"\n')
--- if not config then error(err) end  -- toml.decode: line 2: ...
--- print(config.package.name)
--- ```
---@param text string
---@return table? value
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function toml.decode(text)
    if type(text) ~= "string" then
        error(("bad argument #1 to 'decode' (string expected, got %s)"):format(type(text)), 2)
    end
    return core.decode(text)
end

-- --- dates ------------------------------------------------------------------

local Date = {__tostring = function(self) return self.text end}

local DAYS = {31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}

local function valid_date(y, m, d)
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if m < 1 or m > 12 or d < 1 or d > DAYS[m] then return false end
    if m == 2 and d == 29 then return y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0) end
    return true
end

local function valid_time(h, mi, s)
    return tonumber(h) <= 23 and tonumber(mi) <= 59 and tonumber(s) <= 60
end

--- A date or time for `encode`: an offset date-time
--- (`1979-05-27T07:32:00Z`, `…+02:00`), a local date-time, a local date
--- (`1979-05-27`) or a local time (`07:32:00`, with optional fractions);
--- `T` may be a space. Invalid text returns `nil`, a message and
--- `"invalid"`.
---
--- ```lua
--- toml.encode({released = toml.date("2026-10-04")})   --> 'released = 2026-10-04\n'
--- ```
---@param text string
---@return std.toml.date? date
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function toml.date(text)
    if type(text) ~= "string" then
        error(("bad argument #1 to 'date' (string expected, got %s)"):format(type(text)), 2)
    end
    local ok
    local y, m, d, rest = text:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)(.*)$")
    if y then
        ok = valid_date(y, m, d)
        if ok and rest ~= "" then
            local h, mi, s, frac, zone = rest:match("^[Tt ](%d%d):(%d%d):(%d%d)(%.?%d*)(.*)$")
            ok = h and (frac == "" or #frac > 1) and valid_time(h, mi, s)
            if ok and zone ~= "" then
                local zh, zm = zone:match("^[+-](%d%d):(%d%d)$")
                ok = zone == "Z" or zone == "z" or (zh and tonumber(zh) <= 23 and tonumber(zm) <= 59)
            end
        end
    else
        local h, mi, s, frac = text:match("^(%d%d):(%d%d):(%d%d)(%.?%d*)$")
        ok = h and (frac == "" or #frac > 1) and valid_time(h, mi, s)
    end
    if not ok then return nil, ("toml.date: invalid date or time %q"):format(text), "invalid" end
    return (setmetatable({text = text}, Date)) --[[@as std.toml.date]]
end

---@class std.toml.date
---@field text string

-- --- encode -----------------------------------------------------------------

local function fail(path, what)
    error(("toml.encode: %s at %s"):format(what, path == "" and "the top" or path), 0)
end

local function is_identifier(key)
    return key:match("^[%w_%-]+$") ~= nil
end

local ESCAPES = {['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\t"] = "\\t", ["\n"] = "\\n",
    ["\f"] = "\\f", ["\r"] = "\\r"}

local function valid_utf8(s)
    local i, n = 1, #s
    while i <= n do
        local c = s:byte(i)
        local extra, min
        if c < 0x80 then extra = 0
        elseif c >= 0xC2 and c <= 0xDF then extra, min = 1, 0x80
        elseif c >= 0xE0 and c <= 0xEF then extra, min = 2, 0x800
        elseif c >= 0xF0 and c <= 0xF4 then extra, min = 3, 0x10000
        else return false end
        if extra > 0 then
            local code = c % (2 ^ (6 - extra))
            for k = 1, extra do
                local b = s:byte(i + k)
                if not b or b < 0x80 or b > 0xBF then return false end
                code = code * 64 + b % 64
            end
            if code < min or code > 0x10FFFF or (code >= 0xD800 and code <= 0xDFFF) then return false end
        end
        i = i + extra + 1
    end
    return true
end

local function quote(s, path)
    if not valid_utf8(s) then fail(path, "a string that is not UTF-8") end
    return '"' .. s:gsub('[%c"\\]', function(c)
        return ESCAPES[c] or ("\\u%04X"):format(c:byte())
    end) .. '"'
end

-- A string with line breaks as a multi-line basic string ("""…"""):
-- quotes and backslashes escaped, line breaks kept.
local function multiline(s, path)
    if not valid_utf8(s) then fail(path, "a string that is not UTF-8") end
    return '"""\n' .. s:gsub('[%c"\\]', function(c)
        if c == "\n" then return "\n" end
        return ESCAPES[c] or ("\\u%04X"):format(c:byte())
    end) .. '"""'
end

local function key_text(key, path)
    if type(key) ~= "string" then fail(path, ("a %s key (TOML keys are strings)"):format(type(key))) end
    return is_identifier(key) and key or quote(key, path)
end

local function join(path, key)
    if type(key) == "number" then return ("%s[%d]"):format(path, key) end
    return path == "" and key or path .. "." .. key
end

-- What a table is: "array" (marked, or keys exactly 1..n, n > 0) or
-- "table"; raises for mixed keys and holes.
local function shape(t, path)
    if getmetatable(t) == toml.array then
        local n = #t
        for k in pairs(t) do
            if type(k) ~= "number" or k < 1 or k > n or k ~= math.floor(k) then
                fail(path, "an array with keys other than 1..n")
            end
        end
        return "array"
    end
    local count, max, strings = 0, 0, false
    for k in pairs(t) do
        count = count + 1
        if type(k) == "number" and k >= 1 and k == math.floor(k) then
            if k > max then max = k end
        else
            strings = true
        end
    end
    if count == 0 or (strings and max == 0) then return "table" end
    if strings then fail(path, "a table with both list items and other keys") end
    if max ~= count then fail(path, "a list with a nil hole") end
    return "array"
end

local function is_table_list(t, path)
    if #t == 0 then return false end
    for i = 1, #t do
        local v = t[i]
        if type(v) ~= "table" or getmetatable(v) == Date or shape(v, join(path, i)) ~= "table" then
            return false
        end
    end
    return true
end

local function number_text(x)
    if x ~= x then return "nan" end
    if x == math.huge then return "inf" end
    if x == -math.huge then return "-inf" end
    if x == math.floor(x) and math.abs(x) <= 2 ^ 53 then return ("%.0f"):format(x) end
    local text
    for precision = 15, 17 do
        text = ("%." .. precision .. "g"):format(x)
        if tonumber(text) == x then break end
    end
    if not text:find("[%.eEn]") then text = text .. ".0" end -- a float, not an integer
    return text
end

local value_text

-- An inline table: {a = 1, b = "x"}.
local function inline_table(t, path, seen)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    for _, k in ipairs(keys) do key_text(k, join(path, tostring(k))) end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
        parts[#parts + 1] = key_text(k, path) .. " = " .. value_text(t[k], join(path, k), seen)
    end
    return #parts == 0 and "{}" or "{ " .. table.concat(parts, ", ") .. " }"
end

-- A value written inline (after `key = ` or inside an inline array).
function value_text(v, path, seen)
    local kind = type(v)
    if kind == "string" then
        return v:find("\n", 1, true) and multiline(v, path) or quote(v, path)
    elseif kind == "number" then
        return number_text(v)
    elseif kind == "boolean" then
        return tostring(v)
    elseif kind == "userdata" then
        if int64.is(v) then
            if v:is_unsigned() and v:signed():lt(0) then
                fail(path, "an integer beyond TOML's 64-bit range")
            end
            return tostring(v)
        end
        fail(path, "a userdata")
    elseif kind == "table" then
        if getmetatable(v) == Date then return v.text end
        if seen[v] then fail(path, "a table that contains itself (a cycle)") end
        seen[v] = true
        local text
        if shape(v, path) == "array" then
            local parts = {}
            for i = 1, #v do parts[i] = value_text(v[i], join(path, i), seen) end
            text = "[" .. table.concat(parts, ", ") .. "]"
        else
            text = inline_table(v, path, seen)
        end
        seen[v] = nil
        return text
    end
    fail(path, "a " .. kind .. " (TOML cannot hold it)")
end

--- Writes a table as TOML: keys sorted, plain values first, then tables as
--- `[a.b]` sections and lists of tables as `[[a]]`; bare keys when
--- possible; strings with line breaks as `"""` strings; integers exact
--- (int64 too); dates from `toml.date`. An empty table is a table unless
--- marked with `toml.array`. Raises, naming the key, for values TOML
--- cannot hold: functions, cycles, mixed or holed lists, non-string keys.
--- `opts.indent` indents nested sections.
---
--- ```lua
--- print(toml.encode({package = {name = "app", version = "0.1.0"}}))
--- --> [package]
--- --> name = "app"
--- --> version = "0.1.0"
--- ```
---@param t table
---@param opts? {indent?: string}
---@return string
function toml.encode(t, opts)
    if type(t) ~= "table" or getmetatable(t) == Date then
        error(("bad argument #1 to 'encode' (table expected, got %s)"):format(type(t)), 2)
    end
    if opts ~= nil and type(opts) ~= "table" then
        error(("bad argument #2 to 'encode' (table expected, got %s)"):format(type(opts)), 2)
    end
    local indent = opts and opts.indent or ""
    if type(indent) ~= "string" then error("toml.encode: opts.indent must be a string", 2) end
    local ok, result = pcall(function()
        if shape(t, "") ~= "table" then fail("", "an array (the document is a table)") end
        local out = {}
        local seen = {}
        -- Writes the body of the table `node` at `path` (a list of keys),
        -- then its sections.
        local function section(node, keys, header)
            if seen[node] then fail(table.concat(keys, "."), "a table that contains itself (a cycle)") end
            seen[node] = true
            local path = table.concat(keys, ".")
            local pad = indent:rep(math.max(#keys - 1, 0))
            local names = {}
            for k in pairs(node) do names[#names + 1] = k end
            for _, k in ipairs(names) do key_text(k, path) end
            table.sort(names)
            local plain, tables, lists = {}, {}, {}
            for _, k in ipairs(names) do
                local v = node[k]
                local child = join(path, k)
                if type(v) == "table" and getmetatable(v) ~= Date then
                    local s = shape(v, child)
                    if s == "table" then tables[#tables + 1] = k
                    elseif is_table_list(v, child) then lists[#lists + 1] = k
                    else plain[#plain + 1] = k end
                else
                    plain[#plain + 1] = k
                end
            end
            if header then
                if #out > 0 then out[#out + 1] = "" end
                out[#out + 1] = pad .. header
            end
            for _, k in ipairs(plain) do
                out[#out + 1] = pad .. key_text(k, path) .. " = " .. value_text(node[k], join(path, k), seen)
            end
            for _, k in ipairs(tables) do
                local child = {unpack(keys)}
                child[#child + 1] = key_text(k, path)
                section(node[k], child, "[" .. table.concat(child, ".") .. "]")
            end
            for _, k in ipairs(lists) do
                local child = {unpack(keys)}
                child[#child + 1] = key_text(k, path)
                for _, item in ipairs(node[k]) do
                    section(item, child, "[[" .. table.concat(child, ".") .. "]]")
                end
            end
            seen[node] = nil
        end
        section(t, {}, nil)
        return #out == 0 and "" or table.concat(out, "\n") .. "\n"
    end)
    if not ok then error(result, 2) end
    return result
end

return toml
