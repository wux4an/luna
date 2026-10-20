-- How luna prints a diagnostic (docs/specs/luna-lint.md): rustc's layout
-- (a header with the level and the code, the location, the source line
-- with carets under the span, `help:` and `note:` lines), a one-line
-- short form and a JSON line. A diagnostic:
--   {level = "error"|"warning"|"note", code, name?, message,
--    file?, line?, column?, end_line?, end_column?, label?, help = {...}?, notes = {...}?}
-- Lines and columns count from 1; columns are bytes, shown in terminal
-- columns (a tab as 4, a wide character as 2).
local fs = require("@std.fs")
local utf8 = require("@std.utf8")

local render = {}

local LEVELS = {error = true, warning = true, note = true}
local TAB = "    "

local function check(d)
    if type(d) ~= "table" or not LEVELS[d.level] then
        error("render: a diagnostic with level error, warning or note expected", 3)
    end
    if type(d.message) ~= "string" then error("render: a diagnostic's message expected", 3) end
end

-- Styles per role, made once per depth (@std.color).
local themes = {}
local function painter(depth)
    if not depth or depth == 0 then return function(_, s) return s end end
    local theme = themes[depth]
    if not theme then
        theme = require("@std.color").theme({
            error = {fg = "red", bold = true}, warning = {fg = "yellow", bold = true},
            note = {fg = "cyan", bold = true}, help = {fg = "cyan", bold = true},
            gutter = {fg = "blue", bold = true}, header = {bold = true},
        })
        themes[depth] = theme
    end
    return function(role, s) return s == "" and s or theme[role]:render(s, depth) end
end

-- The lines of a file, or nil.
local function source_lines(path)
    if not path then return nil end
    local text = fs.read(path)
    if not text then return nil end
    local lines = {}
    for line in (text:gsub("\r\n", "\n") .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
    return lines
end

-- A source line as shown: tabs expanded, control characters as text (`^[`
-- for ESC, `<U+009B>` for a C1 control) so a file never moves the cursor.
local function shown(line)
    return (line:gsub("\t", TAB):gsub("[%z\1-\8\11-\31\127]", function(c)
        return c == "\127" and "^?" or "^" .. string.char(c:byte() + 64)
    end):gsub("\194([\128-\159])", function(c) return ("<U+%04X>"):format(c:byte()) end))
end

-- The shown width of a line's first `bytes` bytes (bytes that are not
-- UTF-8 count one column each).
local function width_of(line, bytes)
    local text = shown(line:sub(1, bytes))
    return utf8.width(text) or #text
end

---The diagnostic in rustc's layout, ending with a newline.
---@param d table
---@param opts? {display?: string, depth?: integer} `display`: the path to show (default: `d.file`); `depth`: colors (0 or nil: none)
---@return string
function render.pretty(d, opts)
    check(d)
    opts = opts or {}
    local paint = painter(opts.depth)
    local out = {}
    local head = d.level .. (d.code and "[" .. d.code .. "]" or "")
    out[#out + 1] = paint(d.level, head) .. paint("header", ": " .. d.message)
    local lines = d.line and source_lines(d.file)
    local last = d.end_line or d.line
    local gutter = #tostring(last or 0)
    -- rustc's margin: one space more than the widest line number.
    local pad = (" "):rep(gutter + 1)
    if d.file then
        local location = (opts.display or d.file) .. (d.line and (":" .. d.line .. (d.column and (":" .. d.column) or "")) or "")
        out[#out + 1] = pad .. paint("gutter", "--> ") .. location
    end
    local function code_line(number, text)
        out[#out + 1] = paint("gutter", (" "):rep(gutter + 1 - #tostring(number)) .. number .. " |") .. " " .. shown(text)
    end
    local function caret_line(text, from, to, label)
        local start = width_of(text, from - 1)
        local stop = math.max(width_of(text, to), start + 1)
        local carets = paint(d.level, ("^"):rep(stop - start))
        out[#out + 1] = paint("gutter", pad .. " |") .. " " .. (" "):rep(start) .. carets
            .. (label and (" " .. paint(d.level, label)) or "")
    end
    if lines and lines[d.line] then
        out[#out + 1] = paint("gutter", pad .. " |")
        local first = lines[d.line]
        local column, end_column = d.column, d.end_column
        if not column then
            -- Lua's runtime errors give a line only: its text is the span.
            column = (first:find("%S")) or 1
            end_column = #first:gsub("%s+$", "")
        end
        if last and last > d.line and lines[last] then
            code_line(d.line, first)
            caret_line(first, column, #first)
            if last > d.line + 1 then out[#out + 1] = "..." end
            code_line(last, lines[last])
            caret_line(lines[last], 1, d.end_column or #lines[last], d.label)
        else
            code_line(d.line, first)
            caret_line(first, column, end_column or column, d.label)
        end
        if (d.help and #d.help > 0) or (d.notes and #d.notes > 0) then
            out[#out + 1] = paint("gutter", pad .. " |")
        end
    end
    for _, help in ipairs(d.help or {}) do
        out[#out + 1] = pad .. paint("gutter", " = ") .. paint("help", "help") .. ": " .. help
    end
    for _, note in ipairs(d.notes or {}) do
        out[#out + 1] = pad .. paint("gutter", " = ") .. paint("note", "note") .. ": " .. note
    end
    return table.concat(out, "\n") .. "\n"
end

---`= help: …` lines for `d`, aligned as `render.pretty(d)` aligns its
---own: what comes later under a diagnostic already printed.
---@param d table
---@param helps string[]
---@param opts? {depth?: integer}
---@return string
function render.help(d, helps, opts)
    local paint = painter((opts or {}).depth)
    local pad = (" "):rep(#tostring(d.end_line or d.line or 0) + 1)
    local out = {}
    for _, help in ipairs(helps) do
        out[#out + 1] = pad .. paint("gutter", " = ") .. paint("help", "help") .. ": " .. help .. "\n"
    end
    return table.concat(out)
end

---`file:line:col: level[code]: message`, one line, for editors and grep.
---@param d table
---@param opts? {display?: string}
---@return string
function render.short(d, opts)
    check(d)
    opts = opts or {}
    local where = d.file and ((opts.display or d.file) .. ":" .. (d.line or 1) .. ":" .. (d.column or 1) .. ": ") or ""
    return ("%s%s%s: %s"):format(where, d.level, d.code and "[" .. d.code .. "]" or "", d.message)
end

-- A list as a JSON array even when empty (`{}` would be an object).
local function json_list(list)
    local out = require("@std.json").array()
    for i, v in ipairs(list) do out[i] = v end
    return out
end

---One JSON object, on one line.
---@param d table
---@param opts? {display?: string}
---@return string
function render.json(d, opts)
    check(d)
    opts = opts or {}
    return require("@std.json").encode({
        file = d.file and (opts.display or d.file), line = d.line, column = d.column,
        end_line = d.end_line or d.line, end_column = d.end_column, level = d.level, code = d.code,
        name = d.name, message = d.message, help = d.help and json_list(d.help),
        notes = d.notes and json_list(d.notes),
    })
end

return render
