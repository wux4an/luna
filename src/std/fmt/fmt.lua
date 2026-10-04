-- @std.fmt: formatting for humans (docs/specs/std-fmt.md). A
-- `string.format` that takes any value and counts terminal columns, a
-- readable dump of any value (`inspect`), and the small formatters of
-- everyday output.
local int64 = require("@std.int64")
local utf8 = require("@std.utf8")

---@class std.fmt
local fmt = {}

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

-- Columns of a string (bytes when it is not valid UTF-8).
local function width(s)
    return utf8.width(s) or #s
end

-- --- inspect ----------------------------------------------------------------

local KEYWORDS = {}
for word in ([[and break do else elseif end false for function if in local nil not or repeat return then true until
    while]]):gmatch("%a+") do KEYWORDS[word] = true end

local COLORS = {string = "32", number = "33", boolean = "35", ["nil"] = "35", special = "90"}

local function number_text(n)
    if n ~= n then return "nan" end
    if n == math.huge then return "inf" end
    if n == -math.huge then return "-inf" end
    if n == math.floor(n) and math.abs(n) < 2 ^ 53 then return ("%d"):format(n) end
    for digits = 14, 17 do
        local s = ("%." .. digits .. "g"):format(n)
        if tonumber(s) == n then return s end
    end
    return ("%.17g"):format(n)
end

local ESCAPES = {['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t", ["\0"] = "\\0"}

local function quote(s)
    return '"' .. s:gsub('[%c"\\]', function(c)
        return ESCAPES[c] or ("\\%d"):format(c:byte())
    end) .. '"'
end

-- Keys in a stable order: numbers, then strings, then the rest by text.
local function key_order(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then
        local rank = {number = 1, string = 2}
        local ra, rb = rank[ta] or 3, rank[tb] or 3
        if ra ~= rb then return ra < rb end
        return ta < tb
    end
    if ta == "number" or ta == "string" then return a < b end
    return tostring(a) < tostring(b)
end

local inspect_value

local function paint(text, kind, o)
    if not o.color then return text end
    return "\27[" .. COLORS[kind] .. "m" .. text .. "\27[0m"
end

-- The text of a table: one line when it fits, else one entry per line.
local function inspect_table(t, o, level, path)
    if path[t] then return paint("<cycle>", "special", o) end
    local mt = getmetatable(t)
    if mt and rawget(mt, "__tostring") then
        local ok, text = pcall(tostring, t)
        return ok and tostring(text) or paint("<error in __tostring>", "special", o)
    end
    if level > o.depth then return "{…}" end
    path[t] = true
    local entries, n = {}, 0
    local list = 0
    while rawget(t, list + 1) ~= nil do list = list + 1 end
    local keys = {}
    for k in pairs(t) do
        if not (type(k) == "number" and k >= 1 and k <= list and k == math.floor(k)) then keys[#keys + 1] = k end
    end
    table.sort(keys, key_order)
    local function add(text)
        n = n + 1
        if o.max_items and n > o.max_items then
            if n == o.max_items + 1 then entries[#entries + 1] = "…" end
            return
        end
        entries[#entries + 1] = text
    end
    for i = 1, list do add(inspect_value(t[i], o, level + 1, path)) end
    for _, k in ipairs(keys) do
        local name
        if type(k) == "string" and k:match("^[%a_][%w_]*$") and not KEYWORDS[k] then
            name = k
        else
            name = "[" .. inspect_value(k, o, level + 1, path) .. "]"
        end
        add(name .. " = " .. inspect_value(t[k], o, level + 1, path))
    end
    path[t] = nil
    if #entries == 0 then return "{}" end
    local line = "{" .. table.concat(entries, ", ") .. "}"
    if not o.indent or (not line:find("\n", 1, true) and #line + #o.indent * (level - 1) <= 72) then
        return line
    end
    local pad = o.indent:rep(level)
    return "{\n" .. pad .. table.concat(entries, ",\n" .. pad) .. "\n" .. o.indent:rep(level - 1) .. "}"
end

inspect_value = function(v, o, level, path)
    local kind = type(v)
    if kind == "string" then return paint(quote(v), "string", o) end
    if kind == "number" then return paint(number_text(v), "number", o) end
    if kind == "boolean" or kind == "nil" then return paint(tostring(v), kind, o) end
    if kind == "table" then return inspect_table(v, o, level, path) end
    if kind == "userdata" and int64.is(v) then
        return (v:is_unsigned() and "int64.unsigned(" or "int64(") .. tostring(v) .. ")"
    end
    if kind == "userdata" then
        local mt = getmetatable(v)
        if type(mt) == "table" and mt.__tostring then
            local ok, text = pcall(tostring, v)
            if ok then return tostring(text) end
        end
    end
    return paint("<" .. kind .. ">", "special", o)
end

--- A readable dump of any value: strings quoted, tables with sorted keys
--- (the list part first), one line when it fits, `<cycle>` for a table
--- already being printed, `{…}` past `opts.depth` (8). Options: `indent`
--- (`"  "`; `false` for one line), `color` (ANSI colors), `max_items` (per
--- table). Never errors and never loops.
---
--- ```lua
--- print(fmt.inspect({name = "luna", tags = {"lua"}}))  --> {name = "luna", tags = {"lua"}}
--- ```
---@param value any
---@param opts? {depth?: integer, indent?: string|false, color?: boolean, max_items?: integer}
---@return string
function fmt.inspect(value, opts)
    opts = opts or {}
    local o = {depth = opts.depth or 8, color = opts.color, max_items = opts.max_items}
    if opts.indent == nil then o.indent = "  " else o.indent = opts.indent end
    return inspect_value(value, o, 1, {})
end

-- --- format -----------------------------------------------------------------

-- Pads `text` to `columns` (flags: "-" left-aligns).
local function pad(text, flags, columns)
    local missing = (columns or 0) - width(text)
    if missing <= 0 then return text end
    if flags:find("-", 1, true) then return text .. (" "):rep(missing) end
    return (" "):rep(missing) .. text
end

-- The longest prefix of `text` within `columns`.
local function cut(text, columns)
    if not utf8.valid(text) then return text:sub(1, columns) end
    return utf8.truncate(text, columns)
end

local function format_int64(v, flags, columns, conversion)
    local text
    if conversion == "d" or conversion == "i" then
        text = tostring(v)
    else
        text = v:unsigned():tostring(conversion == "o" and 8 or 16)
        if conversion == "X" then text = text:upper() end
        if flags:find("#", 1, true) and conversion ~= "o" then text = (conversion == "X" and "0X" or "0x") .. text end
    end
    local missing = (columns or 0) - #text
    if missing > 0 and flags:find("0", 1, true) and not flags:find("-", 1, true) then
        local sign = text:match("^[-+]") or ""
        return sign .. ("0"):rep(missing) .. text:sub(#sign + 1)
    end
    return pad(text, flags, columns)
end

--- `string.format`, plus: `%s` takes any value (`tostring`), `%v` any value
--- as `fmt.inspect` on one line, `%q` any value as a Lua literal, `%d`,
--- `%x`, `%X` and `%o` take int64; widths and `%s` precision count
--- terminal columns. Errors as `string.format`'s.
---
--- ```lua
--- fmt.format("%-8s|%v", "日本", {1, 2})  --> "日本    |{1, 2}"
--- ```
---@param spec string
---@param ... any
---@return string
function fmt.format(spec, ...)
    check_string(spec, 1, "format")
    local args, count = {...}, select("#", ...)
    local out, i, arg = {}, 1, 0
    while i <= #spec do
        local percent = spec:find("%", i, true)
        if not percent then
            out[#out + 1] = spec:sub(i)
            break
        end
        out[#out + 1] = spec:sub(i, percent - 1)
        local flags, columns, precision, conversion, stop =
            spec:match("^([-+ #0]*)(%d*)%.?(%d*)(.)()", percent + 1)
        if not conversion then error("invalid conversion '%' to 'format'", 2) end
        if conversion == "%" then
            out[#out + 1] = "%"
        else
            arg = arg + 1
            if arg > count then error(("bad argument #%d to 'format' (no value)"):format(arg + 1), 2) end
            local v = args[arg]
            local w = tonumber(columns)
            local has_precision = spec:sub(stop - 2 - #precision, stop - 2 - #precision) == "."
            if conversion == "s" or conversion == "v" then
                local text = conversion == "s" and tostring(v) or fmt.inspect(v, {indent = false})
                if has_precision then text = cut(text, tonumber(precision) or 0) end
                out[#out + 1] = pad(text, flags, w)
            elseif conversion == "q" then
                out[#out + 1] = type(v) == "string" and ("%q"):format(v) or
                    (type(v) == "table" and fmt.inspect(v, {indent = false}) or tostring(v))
            elseif int64.is(v) and conversion:match("[dixXo]") then
                out[#out + 1] = format_int64(v, flags, w, conversion)
            elseif conversion:match("[cdiouxXeEfgG]") then
                local directive = spec:sub(percent, stop - 1)
                local ok, text = pcall(string.format, directive, v)
                if not ok then
                    error(("bad argument #%d to 'format' (%s)"):format(arg + 1,
                        (tostring(text):match("%((.*)%)$") or tostring(text))), 2)
                end
                out[#out + 1] = text
            else
                error(("invalid option '%%%s' to 'format'"):format(conversion), 2)
            end
        end
        i = stop
    end
    return table.concat(out)
end

--- `fmt.format(spec, ...)` written to stdout.
---
--- ```lua
--- fmt.printf("%-10s %5d\n", name, count)
--- ```
---@param spec string
---@param ... any
function fmt.printf(spec, ...)
    io.stdout:write(fmt.format(spec, ...))
end

-- --- small formatters --------------------------------------------------------

local function trim_zeros(text)
    if text:find(".", 1, true) then text = text:gsub("0+$", ""):gsub("%.$", "") end
    return text
end

--- A size in bytes for humans: `"1.5 MiB"` (IEC, 1024); `opts.si` for
--- `"1.5 MB"` (1000); `opts.decimals` (1), trailing zeros dropped.
---
--- ```lua
--- fmt.bytes(1536000)  --> "1.5 MiB"
--- ```
---@param n number
---@param opts? {si?: boolean, decimals?: integer}
---@return string
function fmt.bytes(n, opts)
    if type(n) ~= "number" then error("bad argument #1 to 'bytes' (number expected)", 2) end
    opts = opts or {}
    local base = opts.si and 1000 or 1024
    local units = opts.si and {"B", "kB", "MB", "GB", "TB", "PB", "EB"} or {"B", "KiB", "MiB", "GiB", "TiB", "PiB", "EiB"}
    local sign = n < 0 and "-" or ""
    local value, unit = math.abs(n), 1
    while value >= base and unit < #units do
        value, unit = value / base, unit + 1
    end
    if unit == 1 then return ("%s%d B"):format(sign, value) end
    return sign .. trim_zeros(("%." .. (opts.decimals or 1) .. "f"):format(value)) .. " " .. units[unit]
end

--- A number with thousands separators: `opts.separator` (`","`),
--- `opts.decimal` (`"."`), `opts.decimals` (as needed). int64 values too.
---
--- ```lua
--- fmt.number(1234567.891, {decimals = 2})  --> "1,234,567.89"
--- ```
---@param n number|std.int64.value
---@param opts? {separator?: string, decimal?: string, decimals?: integer}
---@return string
function fmt.number(n, opts)
    opts = opts or {}
    local text
    if int64.is(n) then
        text = tostring(n)
    elseif type(n) == "number" then
        text = opts.decimals and ("%." .. opts.decimals .. "f"):format(n) or number_text(n)
    else
        error("bad argument #1 to 'number' (number expected)", 2)
    end
    local sign, whole, fraction = text:match("^(-?)(%d+)%.?(%d*)$")
    if not whole then return text end -- nan, inf, exponents
    whole = whole:reverse():gsub("(%d%d%d)", "%1" .. (opts.separator or ",")):reverse()
    whole = whole:gsub("^" .. (opts.separator or ","):gsub("%p", "%%%0"), "")
    return sign .. whole .. (fraction ~= "" and (opts.decimal or ".") .. fraction or "")
end

--- An English ordinal: `"1st"`, `"2nd"`, `"3rd"`, `"11th"`, `"22nd"`.
---
--- ```lua
--- fmt.ordinal(23)  --> "23rd"
--- ```
---@param n integer
---@return string
function fmt.ordinal(n)
    if type(n) ~= "number" or n ~= math.floor(n) then error("bad argument #1 to 'ordinal' (integer expected)", 2) end
    local last_two, last = math.abs(n) % 100, math.abs(n) % 10
    local suffix = "th"
    if last_two < 11 or last_two > 13 then
        suffix = ({"st", "nd", "rd"})[last] or "th"
    end
    return ("%d%s"):format(n, suffix)
end

--- `n` and the word in singular or plural (English): `plural` defaults to
--- `singular .. "s"`.
---
--- ```lua
--- fmt.plural(3, "file")                  --> "3 files"
--- fmt.plural(1, "child", "children")     --> "1 child"
--- ```
---@param n number
---@param singular string
---@param plural? string
---@return string
function fmt.plural(n, singular, plural)
    check_string(singular, 2, "plural")
    return number_text(n) .. " " .. (n == 1 and singular or (plural or singular .. "s"))
end

local BORDERS = {
    ascii = {top = {"+", "-", "+", "+"}, rule = {"+", "-", "+", "+"}, bottom = {"+", "-", "+", "+"}, side = "|"},
    rounded = {top = {"╭", "─", "┬", "╮"}, rule = {"├", "─", "┼", "┤"}, bottom = {"╰", "─", "┴", "╯"}, side = "│"},
}

--- Rows as text with columns aligned by terminal width. `opts.header`
--- (the first row is a header, followed by a rule), `opts.align` (per
--- column: `"left"`, `"right"`, `"center"`), `opts.border` (`"none"`,
--- `"ascii"`, `"rounded"`). Cells go through `tostring`; `nil` is empty.
---
--- ```lua
--- io.write(fmt.table({{"name", "size"}, {"a.txt", "1 KiB"}}, {header = true}))
--- ```
---@param rows any[][]
---@param opts? {header?: boolean, align?: ("left"|"right"|"center")[], border?: "none"|"ascii"|"rounded"}
---@return string
function fmt.table(rows, opts)
    if type(rows) ~= "table" then error("bad argument #1 to 'table' (table expected)", 2) end
    opts = opts or {}
    local cells, widths, columns = {}, {}, 0
    for r, row in ipairs(rows) do
        cells[r] = {}
        local n = table.maxn(row)
        if n > columns then columns = n end
        for c = 1, n do
            local text = row[c] == nil and "" or tostring(row[c])
            cells[r][c] = text
            widths[c] = math.max(widths[c] or 0, width(text))
        end
    end
    if #cells == 0 then return "" end
    for c = 1, columns do widths[c] = widths[c] or 0 end
    local align = opts.align or {}
    local function cell(text, c)
        local missing = widths[c] - width(text)
        local a = align[c] or "left"
        if a == "right" then return (" "):rep(missing) .. text end
        if a == "center" then
            local before = math.floor(missing / 2)
            return (" "):rep(before) .. text .. (" "):rep(missing - before)
        end
        return text .. (" "):rep(missing)
    end
    local out = {}
    local border = BORDERS[opts.border or "none"]
    if not border then
        for r = 1, #cells do
            local parts = {}
            for c = 1, columns do parts[c] = cell(cells[r][c] or "", c) end
            out[#out + 1] = (table.concat(parts, "  "):gsub("%s+$", ""))
            if r == 1 and opts.header then
                local rule = {}
                for c = 1, columns do rule[c] = ("-"):rep(widths[c]) end
                out[#out + 1] = table.concat(rule, "  ")
            end
        end
    else
        local function line(kind)
            local b, parts = border[kind], {}
            for c = 1, columns do parts[c] = b[2]:rep(widths[c] + 2) end
            return b[1] .. table.concat(parts, b[3]) .. b[4]
        end
        out[#out + 1] = line("top")
        for r = 1, #cells do
            local parts = {}
            for c = 1, columns do parts[c] = " " .. cell(cells[r][c] or "", c) .. " " end
            out[#out + 1] = border.side .. table.concat(parts, border.side) .. border.side
            if r == 1 and opts.header then out[#out + 1] = line("rule") end
        end
        out[#out + 1] = line("bottom")
    end
    return table.concat(out, "\n") .. "\n"
end

return fmt
