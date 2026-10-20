-- luna lint --fix (docs/specs/luna-lint.md): the fixes lints mark safe,
-- applied to the files. luna's lints give theirs (`fix`: the text that
-- replaces the diagnostic's range); for LuaLS's, luna writes the ones it
-- can prove safe here (`unused-local` -> `_name`).
local fs = require("@std.fs")

local fix = {}

-- The byte offset (1-based) of `units` UTF-16 units into `text` from byte
-- `at`: LSP's columns count UTF-16 units, and a file is UTF-8.
local function advance(text, at, units)
    while units > 0 and at <= #text do
        local byte = text:byte(at)
        local size = byte < 0x80 and 1 or byte < 0xE0 and 2 or byte < 0xF0 and 3 or 4
        at = at + size
        units = units - (size == 4 and 2 or 1)
    end
    return at
end

-- The byte offset where each line starts.
local function line_starts(text)
    local starts, at = {1}, 1
    while true do
        local newline = text:find("\n", at, true)
        if not newline then return starts end
        at = newline + 1
        starts[#starts + 1] = at
    end
end

-- The fix LuaLS's `unused-local` does not give: `_name`, when the name
-- appears nowhere else in the file (not even in a comment or a string),
-- so no write or other scope can refer to it.
local function unused_local(text, name)
    if not name:match("^[%a][%w_]*$") then return nil end
    local count = 0
    for _ in text:gmatch("%f[%w_]" .. name .. "%f[^%w_]") do count = count + 1 end
    return count == 1 and "_" .. name or nil
end

-- What a diagnostic's range is in `text`: its first and last byte.
local function span(text, starts, d)
    local first = starts[d.line] and advance(text, starts[d.line], d.column - 1)
    local stop = starts[d.end_line] and advance(text, starts[d.end_line], d.end_column)
    if not first or not stop or stop < first then return nil end
    return first, stop - 1
end

---Applies the fixes of `diagnostics` that belong to `text` (one file's):
---the new text and how many fixes went in. A fix that overlaps another
---is left for a next run.
---@param text string
---@param diagnostics table[] luna lint's (`fix`, `name`, ranges)
---@return string text
---@return integer count
function fix.apply(text, diagnostics)
    local starts = line_starts(text)
    local edits = {}
    for _, d in ipairs(diagnostics) do
        local first, last = span(text, starts, d)
        if first then
            local replacement = d.fix
            if not replacement and d.name == "unused-local" then
                replacement = unused_local(text, text:sub(first, last))
            end
            if replacement then edits[#edits + 1] = {first = first, last = last, text = replacement} end
        end
    end
    table.sort(edits, function(a, b) return a.first > b.first end)
    local count, limit = 0, #text + 1
    for _, edit in ipairs(edits) do
        if edit.last < limit then
            text = text:sub(1, edit.first - 1) .. edit.text .. text:sub(edit.last + 1)
            count = count + 1
            limit = edit.first
        end
    end
    return text, count
end

---Fixes every file of `diagnostics`: how many fixes and how many files
---changed, or nil and a message when a file cannot be read or written.
---@param diagnostics table[]
---@return integer? count
---@return (integer|string)? files_or_message
function fix.run(diagnostics)
    local by_file, order = {}, {}
    for _, d in ipairs(diagnostics) do
        if not by_file[d.file] then
            by_file[d.file] = {}
            order[#order + 1] = d.file
        end
        local list = by_file[d.file]
        list[#list + 1] = d
    end
    local total, changed = 0, 0
    for _, file in ipairs(order) do
        local text, err = fs.read(file)
        if not text then return nil, err end
        local fixed, count = fix.apply(text, by_file[file])
        if count > 0 then
            local info = fs.stat(file)
            local ok, write_err = fs.write(file, fixed, {atomic = true, mode = info and info.mode})
            if not ok then return nil, write_err end
            total, changed = total + count, changed + 1
        end
    end
    return total, changed
end

return fix
