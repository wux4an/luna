-- @std.csv: CSV per RFC 4180 and the common dialects
-- (docs/specs/std-csv.md). One parser serves `decode` and the streaming
-- `rows`: it reads blocks and parses whole records, keeping an incomplete
-- record for the next block, so big files use constant memory.

---@class std.csv
local csv = {}

local BOM = "\239\187\191"
local CHUNK = 65536

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

local function options(opts, func)
    opts = opts or {}
    if type(opts) ~= "table" then error(("bad argument #2 to '%s' (table expected)"):format(func), 3) end
    local delimiter, quote = opts.delimiter or ",", opts.quote or '"'
    for _, c in ipairs({delimiter, quote}) do
        if type(c) ~= "string" or #c ~= 1 or c == "\r" or c == "\n" then
            error(("csv.%s: delimiter and quote must be one byte (not a line break)"):format(func), 3)
        end
    end
    if delimiter == quote then error(("csv.%s: delimiter and quote must differ"):format(func), 3) end
    return {delimiter = delimiter, quote = quote, header = opts.header, strict = opts.strict,
        crlf = opts.crlf ~= false, bom = opts.bom}
end

-- Line breaks in s: "\r\n", "\n" or a lone "\r" each count once.
local function count_lines(s)
    local _, crlf = s:gsub("\r\n", "")
    local _, lf = s:gsub("\n", "")
    local _, cr = s:gsub("\r", "")
    return lf + cr - crlf
end

-- A parser: feed(text, final) returns the complete rows (lists of
-- strings), and an error message when a record is malformed (the rows
-- before it are returned too).
local function parser(o)
    local buffer, line_base, started = "", 1, false
    local special = "[" .. ("%" .. o.delimiter) .. ("%" .. o.quote) .. "\r\n]"

    local function position(at)
        local before = buffer:sub(1, at - 1)
        local line = line_base + count_lines(before)
        local last = before:match(".*()[\r\n]") or 0
        return ("line %d, column %d"):format(line, at - last)
    end

    -- One record at i: fields, next index; nil when more input is needed;
    -- false, message on an error.
    local function record(i, final)
        local fields, pos, n = {}, i, #buffer
        local empty_line = buffer:sub(i, i) == "\n" or buffer:sub(i, i) == "\r"
        while true do
            local c = buffer:sub(pos, pos)
            local field, stop
            if c == o.quote then
                local parts, j = {}, pos + 1
                while true do
                    local k = buffer:find(o.quote, j, true)
                    if not k then
                        if final then return false, position(pos) .. ": unterminated quoted field" end
                        return nil
                    end
                    parts[#parts + 1] = buffer:sub(j, k - 1)
                    if k == n and not final then return nil end
                    if buffer:sub(k + 1, k + 1) == o.quote then
                        parts[#parts + 1] = o.quote
                        j = k + 2
                    else
                        stop = k + 1
                        break
                    end
                end
                field = table.concat(parts)
                local after = buffer:sub(stop, stop)
                if after ~= "" and after ~= o.delimiter and after ~= "\r" and after ~= "\n" then
                    return false, position(stop) .. ": text after a closing quote"
                end
            else
                local k = buffer:find(special, pos)
                if not k then
                    if not final then return nil end
                    k = n + 1
                elseif buffer:sub(k, k) == o.quote then
                    return false, position(k) .. ": quote in an unquoted field"
                end
                field, stop = buffer:sub(pos, k - 1), k
            end
            fields[#fields + 1] = field
            local after = buffer:sub(stop, stop)
            if after == o.delimiter then
                pos = stop + 1
            elseif after == "" then
                return fields, stop
            elseif after == "\n" then
                return (empty_line and #fields == 1 and field == "") and {} or fields, stop + 1
            else -- "\r", maybe "\r\n"
                if stop == n and not final then return nil end
                local next_ = buffer:sub(stop + 1, stop + 1) == "\n" and stop + 2 or stop + 1
                return (empty_line and #fields == 1 and field == "") and {} or fields, next_
            end
        end
    end

    return function(text, final)
        buffer = buffer .. text
        if not started and (#buffer >= 3 or final) then
            if buffer:sub(1, 3) == BOM then buffer = buffer:sub(4) end
            started = true
        end
        if not started then return {} end
        local rows, i = {}, 1
        while i <= #buffer do
            local fields, next_ = record(i, final)
            if fields == nil then break end
            if fields == false then return rows, next_ end
            if #fields > 0 then
                rows[#rows + 1] = fields
                rows[#rows].line = line_base + count_lines(buffer:sub(1, i - 1))
            end
            i = next_
        end
        line_base = line_base + count_lines(buffer:sub(1, i - 1))
        buffer = buffer:sub(i)
        return rows
    end
end

-- Turns rows into records when opts.header asks for it.
local function recorder(o)
    local names = type(o.header) == "table" and o.header or nil
    return function(row)
        local line = row.line
        row.line = nil
        if not o.header then return row end
        if not names then
            names = row
            return nil
        end
        if o.strict and #row ~= #names then
            return false, ("line %d: %d field(s), expected %d"):format(line, #row, #names)
        end
        local record = {}
        for i, value in ipairs(row) do
            record[names[i] or i] = value
        end
        return record
    end
end

--- The rows of CSV text (lists of strings), or records with
--- `opts.header` (`true`: the first row names the fields; a list: the
--- names). Options: `delimiter` (`","`), `quote` (`'"'`), `strict` (rows
--- must have the header's field count). A UTF-8 BOM is skipped; empty
--- lines are skipped. Malformed input returns `nil, message, "invalid"`
--- with line and column.
---
--- ```lua
--- local people = assert(csv.decode(text, {header = true}))
--- print(people[1].name)
--- ```
---@param text string
---@param opts? {delimiter?: string, quote?: string, header?: boolean|string[], strict?: boolean}
---@return table[]? rows
---@return string? message
---@return string? code
function csv.decode(text, opts)
    check_string(text, 1, "decode")
    local o = options(opts, "decode")
    local rows, message = parser(o)(text, true)
    if message then return nil, "csv.decode: " .. message, "invalid" end
    local to_record, out = recorder(o), {}
    for _, row in ipairs(rows) do
        local record, err = to_record(row)
        if record == false then return nil, "csv.decode: " .. err, "invalid" end
        if record then out[#out + 1] = record end
    end
    return out
end

--- An iterator over the rows (or records) of a string, an open file or any
--- object with `read(n)`; same options as `decode`. A malformed record is
--- yielded as a `false, message, "invalid"` item (a `nil` would end the
--- loop), then the iteration ends.
---
--- ```lua
--- for row, err in csv.rows(assert(fs.open("big.csv")), {header = true}) do
---     if err then error(err) end
---     print(row.name)
--- end
--- ```
---@param source string|{read: fun(self: any, n: integer): string?}
---@param opts? {delimiter?: string, quote?: string, header?: boolean|string[], strict?: boolean}
---@return fun(): table|false|nil, string?, string?
function csv.rows(source, opts)
    local o = options(opts, "rows")
    if type(source) ~= "string" and not (type(source) == "table" or type(source) == "userdata") then
        error("bad argument #1 to 'rows' (string or readable object expected)", 2)
    end
    local feed, to_record = parser(o), recorder(o)
    local pending, index, done, failed = {}, 1, false, false
    local consumed, error_after = false, nil
    local function fill()
        while index > #pending and not done do
            if error_after then
                local message = error_after
                error_after = nil
                return nil, message
            end
            local chunk, final
            if type(source) == "string" then
                chunk, final = consumed and "" or source, true
                consumed = true
            else
                chunk = source:read(CHUNK)
                final = chunk == nil
            end
            local rows, message = feed(chunk or "", final)
            pending, index = rows, 1
            if message then
                error_after = "csv.rows: " .. message
            elseif final then
                done = true
            end
        end
        return true
    end
    return function()
        if failed then return nil end
        while true do
            if index > #pending and error_after then
                failed = true
                local message = error_after
                error_after = nil
                return false, message, "invalid"
            end
            local ok, message = fill()
            if not ok then
                failed = true
                return false, message, "invalid"
            end
            if index > #pending then return nil end
            local row = pending[index]
            index = index + 1
            local record, err = to_record(row)
            if record == false then
                failed = true
                return false, "csv.rows: " .. err, "invalid"
            end
            if record then return record end
        end
    end
end

-- A field as written: quoted only when needed.
local function encode_field(value, o)
    local s = value == nil and "" or tostring(value)
    if s:find("[\r\n]") or s:find(o.delimiter, 1, true) or s:find(o.quote, 1, true) or s:match("^%s") or s:match("%s$") then
        return o.quote .. s:gsub(o.quote:gsub("%p", "%%%0"), o.quote .. o.quote) .. o.quote
    end
    return s
end

local function encode_row(row, o)
    local fields = {}
    local n = table.maxn(row)
    for i = 1, n do fields[i] = encode_field(row[i], o) end
    if n == 1 and fields[1] == "" then fields[1] = o.quote .. o.quote end -- not an empty line
    return table.concat(fields, o.delimiter) .. (o.crlf and "\r\n" or "\n")
end

local function as_list(row, o)
    if not (type(o.header) == "table") then return row end
    local list = {}
    for i, name in ipairs(o.header) do list[i] = row[name] end
    return list
end

--- CSV text from rows (lists), or from records with `opts.header` (a list
--- of field names, written as the first row). Fields are quoted only when
--- needed. Options: `delimiter`, `quote`, `crlf` (default true, as RFC
--- 4180), `bom`.
---
--- ```lua
--- csv.encode({{"a", "b,c"}})  --> 'a,"b,c"\r\n'
--- ```
---@param rows table[]
---@param opts? {delimiter?: string, quote?: string, header?: string[], crlf?: boolean, bom?: boolean}
---@return string
function csv.encode(rows, opts)
    if type(rows) ~= "table" then error("bad argument #1 to 'encode' (table expected)", 2) end
    local o = options(opts, "encode")
    local out = {}
    if o.bom then out[1] = BOM end
    if type(o.header) == "table" then out[#out + 1] = encode_row(o.header, o) end
    for _, row in ipairs(rows) do out[#out + 1] = encode_row(as_list(row, o), o) end
    return table.concat(out)
end

---@class std.csv.writer
---@field write fun(self: std.csv.writer, row: table): true?, string?, string?

--- A writer of rows to an open file (or any object with `write`): `:write(row)`
--- per row; with `opts.header` (a list), the header row comes first.
---
--- ```lua
--- local w = csv.writer(assert(fs.open("out.csv", "w")), {header = {"id", "name"}})
--- w:write({id = 1, name = "ann"})
--- ```
---@param file {write: fun(self: any, s: string): any}
---@param opts? {delimiter?: string, quote?: string, header?: string[], crlf?: boolean, bom?: boolean}
---@return std.csv.writer
function csv.writer(file, opts)
    local o = options(opts, "writer")
    local first = true
    return {
        write = function(_, row)
            local text = encode_row(as_list(row, o), o)
            if first then
                first = false
                local head = (o.bom and BOM or "") .. (type(o.header) == "table" and encode_row(o.header, o) or "")
                text = head .. text
            end
            return file:write(text)
        end,
    }
end

return csv
