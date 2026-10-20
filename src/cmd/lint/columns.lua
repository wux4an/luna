-- LuaLS's columns (LSP's: UTF-16 units from 0) as byte positions of a
-- line, counted as LuaLS counts them (its encoder/utf16.lua): a valid
-- UTF-8 sequence is one unit (two above U+FFFF), and every byte that is
-- not part of one is a unit of its own. Shared by the rendering (where
-- the carets go) and --fix (what a fix replaces).
local columns = {}

-- UTF-8's sequences as LuaLS reads them: byte length and UTF-16 units.
local SEQUENCES = {
    {"^[%z\1-\127]", 1, 1},
    {"^[\194-\223][\128-\191]", 2, 1},
    {"^\224[\160-\191][\128-\191]", 3, 1},
    {"^[\225-\236][\128-\191][\128-\191]", 3, 1},
    {"^\237[\128-\159][\128-\191]", 3, 1},
    {"^[\238-\239][\128-\191][\128-\191]", 3, 1},
    {"^\240[\144-\191][\128-\191][\128-\191]", 4, 2},
    {"^[\241-\243][\128-\191][\128-\191][\128-\191]", 4, 2},
    {"^\244[\128-\143][\128-\191][\128-\191]", 4, 2},
}

---The byte (from 1) just after `units` UTF-16 units of `line`, from its
---start; past the end, the line's length + 1.
---@param line string
---@param units integer
---@return integer
function columns.byte(line, units)
    local at = 1
    while units > 0 and at <= #line do
        local size, count = 1, 1
        for _, seq in ipairs(SEQUENCES) do
            if line:find(seq[1], at) then
                size, count = seq[2], seq[3]
                break
            end
        end
        at = at + size
        units = units - count
    end
    return at
end

---A diagnostic's range in bytes of its lines: `column` (the first byte)
---and `end_column` (the last), from LuaLS's UTF-16 columns (`column`
---from 1, `end_column` the units before the end). Lines the text does not
---have keep their columns.
---@param d table {line, column, end_line, end_column}
---@param lines string[] the file's lines
function columns.convert(d, lines)
    local first, last = lines[d.line], lines[d.end_line]
    if first then d.column = columns.byte(first, d.column - 1) end
    if last then d.end_column = columns.byte(last, d.end_column) - 1 end
    if d.end_line == d.line and d.end_column < d.column then d.end_column = d.column end
end

return columns
