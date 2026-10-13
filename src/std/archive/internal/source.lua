-- @std.archive's reading parts (docs/specs/std-archive.md): buffered input
-- over a string or a stream, decompression one bounded step at a time,
-- and numbers parsed by hand from the digits the formats define (never
-- tonumber, which takes "nan", "0x10" or " -1"). Internal.

local M = {}

-- The most a stream is asked for at once, and the most a step produces.
M.CHUNK = 65536
-- The largest integer a Lua number holds exactly.
M.EXACT = 2 ^ 53

-- Sources ----------------------------------------------------------------------------

---Input read through `pull()`, which answers a string, `nil` at the end,
---or `nil, message, code`.
---@class std.archive.source
---@field package pull fun(): string?, string?, string?
---@field package buf string
---@field package pos integer
---@field package ended boolean
---@field package failure table?
local Source = {}
Source.__index = Source

---@return std.archive.source
function M.new(pull)
    return setmetatable({pull = pull, buf = "", pos = 1, ended = false}, Source)
end

---A source over a whole string.
---@param data string
---@return std.archive.source
function M.of_string(data)
    local src = M.new(function() return nil end)
    src.buf = data
    return src
end

---A pull function over an object with `read(n)` (a file, a connection, a
---response body): `""` counts as the end, so a stream that answers it
---forever cannot hang the reader.
---@return fun(): string?, string?, string?
function M.reading(stream)
    return function()
        local data, message, code = stream:read(M.CHUNK)
        if data == nil or data == "" then return nil, message, code end
        return data
    end
end

local function available(self) return #self.buf - self.pos + 1 end

-- Pulls one more piece into the buffer: true, false at the end, or nil,
-- message, code.
local function fill(self)
    if self.failure then return nil, self.failure[1], self.failure[2] end
    if self.ended then return false end
    local data, message, code = self.pull()
    if data == nil then
        if message then
            self.failure = {message, code}
            return nil, message, code
        end
        self.ended = true
        return false
    end
    if self.pos > #self.buf then
        self.buf = data
    else
        self.buf = self.buf:sub(self.pos) .. data
    end
    self.pos = 1
    return true
end

---Exactly `n` bytes; `false` when the input ended before the first of
---them; `nil, "truncated"` when it ended in the middle; or the input's
---`nil, message, code`.
---@param n integer
---@return string|false|nil data
---@return string? message
---@return string? code
function Source:need(n)
    while available(self) < n do
        local more, message, code = fill(self)
        if more == nil then return nil, message, code end
        if not more then
            if available(self) == 0 then return false end
            return nil, "the data ends inside a header", "truncated"
        end
    end
    local data = self.buf:sub(self.pos, self.pos + n - 1)
    self.pos = self.pos + n
    return data
end

---Up to `n` bytes (what the buffer holds, or one more piece): `nil` at the
---end, or the input's `nil, message, code`.
---@param n integer
---@return string? data
---@return string? message
---@return string? code
function Source:some(n)
    if available(self) == 0 then
        local more, message, code = fill(self)
        if more == nil then return nil, message, code end
        if not more then return nil end
    end
    local data = self.buf:sub(self.pos, self.pos + n - 1)
    self.pos = self.pos + #data
    return data
end

---Reads everything that is left, keeping nothing (a compressed stream's
---end checked), at most `max` bytes (nil: no limit): true, or nil,
---message, code.
---@param max integer?
---@return true|nil
---@return string? message
---@return string? code
function Source:drain(max)
    local seen = available(self)
    self.pos = #self.buf + 1
    while true do
        if max and seen > max then return nil, "more data after the archive's end than max allows", "too_long" end
        local more, message, code = fill(self)
        if more == nil then return nil, message, code end
        if not more then return true end
        seen = seen + available(self)
        self.pos = #self.buf + 1
    end
end

-- Decompression ----------------------------------------------------------------------

---A pull function giving what a decompressor of `format` (an
---@std.compress format module) makes of what `pull` gives, at most 64 KiB
---at a time: a few bytes that would expand to gigabytes never do at once.
---The stream's end is checked when the input ends (`"truncated"`).
---@param pull fun(): string?, string?, string?
---@param format table
---@return fun(): string?, string?, string?
function M.decompressing(pull, format)
    local dec = format.decompressor({max = false})
    local raw, from, done = "", 1, false
    return function()
        while not done do
            if from > #raw then
                local data, message, code = pull()
                if data == nil then
                    if message then return nil, message, code end
                    done = true
                    local _, m, c = dec:finish()
                    if m then return nil, m, c end
                    return nil
                end
                raw, from = data, 1
            end
            local piece, next, status = dec:_step(raw, from)
            if not piece then return nil, next, status end
            local progress = next > from or #piece > 0
            from = next
            if status == "end" then
                done = true
                if from <= #raw then return nil, "data after the end of the compressed stream", "invalid" end
                local _, m, c = dec:finish()
                if m then return nil, m, c end
            elseif not progress and status ~= "input" then
                return nil, "the compressed stream cannot go on", "invalid"
            end
            if #piece > 0 then return piece end
        end
        return nil
    end
end

-- Numbers ----------------------------------------------------------------------------

---An octal field (tar): digits after optional spaces, ended by a space or
---a NUL, or GNU's base-256 (first byte 0x80 or 0xff). The number, or nil,
---message, code (`"invalid"`; `"unsupported"` past 2^53).
---@param field string
---@return number|nil
---@return string? message
---@return string? code
function M.octal(field)
    local first = field:byte(1)
    if first == 0x80 or first == 0xff then
        local value = 0
        if first == 0x80 then
            for i = 2, #field do
                value = value * 256 + field:byte(i)
                if value > M.EXACT then return nil, "a number past 2^53", "unsupported" end
            end
            return value
        end
        for i = 2, #field do       -- negative: two's complement
            value = value * 256 + (255 - field:byte(i))
            if value >= M.EXACT then return nil, "a number past 2^53", "unsupported" end
        end
        return -(value + 1)
    end
    local digits = field:match("^ *([0-7]*)[ %z]*$")
    if not digits then return nil, "a malformed number", "invalid" end
    if #digits == 0 then return 0 end
    local value = 0
    for i = 1, #digits do
        value = value * 8 + (digits:byte(i) - 48)
    end
    if value > M.EXACT then return nil, "a number past 2^53", "unsupported" end
    return value
end

---A decimal number (pax): digits only, with `signed` a leading "-", with
---`fraction` a fraction (dropped: times are whole seconds, rounded down).
---@param text string
---@param signed? boolean
---@param fraction? boolean
---@return number|nil
---@return string? message
---@return string? code
function M.decimal(text, signed, fraction)
    local pattern = (signed and "^(%-?)" or "^()") .. "(%d+)" .. (fraction and "%.?(%d*)$" or "()$")
    local sign, digits, part = text:match(pattern)
    if not digits then return nil, ("a malformed number %q"):format(text), "invalid" end
    if #digits > 16 then return nil, "a number past 2^53", "unsupported" end
    local value = 0
    for i = 1, #digits do value = value * 10 + (digits:byte(i) - 48) end
    if value > M.EXACT then return nil, "a number past 2^53", "unsupported" end
    if sign == "-" then
        if type(part) == "string" and part:find("[1-9]") then value = value + 1 end
        return -value
    end
    return value
end

---The little-endian unsigned integer of `n` bytes at `at` (zip).
---@param data string
---@param at integer
---@param n integer
---@return number
function M.le(data, at, n)
    local value = 0
    for i = at + n - 1, at, -1 do value = value * 256 + data:byte(i) end
    return value
end

---`value` as `n` little-endian bytes (zip).
---@param value number
---@param n integer
---@return string
function M.le_bytes(value, n)
    local out = {}
    for i = 1, n do
        local byte = value % 256
        out[i] = string.char(byte)
        value = (value - byte) / 256
    end
    return table.concat(out)
end

return M
