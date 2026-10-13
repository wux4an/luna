-- @std.archive.zip: zip archives (PKWARE's APPNOTE 6.3.10): store and
-- deflate, zip64, data descriptors, Unix modes, Info-ZIP's extended
-- timestamp; read from a path or a string with random access
-- (docs/specs/std-archive.md).
local deflate = require("@std.compress.deflate")
local fs = require("@std.fs")
local hash = require("@std.hash")
local source = require("@std.archive.internal.source")

---@class std.archive.zip
local zip = {}

local MAX = 1024 * 1024 * 1024
local ENTRIES = 100000
local READ_ALL = 64 * 1024 * 1024
local LINK_MAX = 4096
-- The end record (22 bytes) and its comment (at most 65535) end the data.
local TAIL = 22 + 65535

local le = source.le

local function bad(func, message, level)
    error(("bad argument to 'archive.zip.%s' (%s)"):format(func, message), (level or 2) + 1)
end

local function options(opts, allowed, func)
    if opts == nil then return {} end
    if type(opts) ~= "table" then bad(func, "options: a table expected", 3) end
    for key in pairs(opts) do
        if not allowed[key] then bad(func, ("unknown option '%s'"):format(tostring(key)), 3) end
    end
    return opts
end

local function limit_of(opts, key, default, func)
    local value = opts[key]
    if value == nil then return default end
    if value == false then return nil end
    if type(value) ~= "number" or value % 1 ~= 0 or value < 1 then
        bad(func, ("%s: a positive integer or false expected, got %s"):format(key, tostring(value)), 3)
    end
    return value
end

-- Random access ----------------------------------------------------------------------

-- Bytes [at, at + n) of the archive (0-based `at`), maybe fewer at its end;
-- or nil, message, code.
local function string_access(data)
    return {size = #data, read_at = function(_, at, n) return data:sub(at + 1, at + n) end}
end

local function file_access(file)
    local size, message, code = file:seek(0, "end")
    if not size then return nil, message, code end
    return {size = size, file = file, read_at = function(_, at, n)
        local ok, m, c = file:seek(at, "set")
        if not ok then return nil, m, c end
        if n == 0 then return "" end
        local data
        data, m, c = file:read(n)
        if data == nil then
            if m then return nil, m, c end
            return ""
        end
        return data
    end}
end

-- Dates --------------------------------------------------------------------------------

-- Days from 1970-01-01 to a civil date (proleptic Gregorian).
local function days_from_civil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

-- A DOS date and time, read as UTC (as luna writes them).
local function dos_time(date, time)
    local year, month, day = 1980 + math.floor(date / 512), math.floor(date / 32) % 16, date % 32
    month = math.max(1, math.min(12, month))
    day = math.max(1, day)
    local h, m, s = math.floor(time / 2048), math.floor(time / 32) % 64, (time % 32) * 2
    return days_from_civil(year, month, day) * 86400 + h * 3600 + m * 60 + s
end

-- Reading ----------------------------------------------------------------------------

---A zip reader: entries from the central directory, readable in any order.
---@class std.archive.zip.reader
---@field package access table
---@field package list std.archive.entry[]
---@field package by_name table<string, std.archive.entry>
---@field package at integer
---@field package max integer?
---@field package through integer
---@field package file std.fs.file?
local Reader = {}
Reader.__index = Reader

local Entry = {}
Entry.__index = Entry

local function err(message, code) return nil, "archive.zip: " .. message, code end

-- The extra fields of a header: a table of id -> data.
local function extras(data)
    local fields, at = {}, 1
    while at + 3 <= #data do
        local id, size = le(data, at, 2), le(data, at + 2, 2)
        if at + 3 + size > #data then break end
        fields[id] = fields[id] or data:sub(at + 4, at + 3 + size)
        at = at + 4 + size
    end
    return fields
end

-- One central directory entry at `at` (0-based offset): the entry and the
-- offset after it, or nil, message, code.
local function central_entry(access, at, limit)
    local fixed, message, code = access:read_at(at, 46)
    if not fixed then return nil, message, code end
    if #fixed < 46 or fixed:sub(1, 4) ~= "PK\1\2" then return err("a damaged central directory", "invalid") end
    local name_len, extra_len, comment_len = le(fixed, 29, 2), le(fixed, 31, 2), le(fixed, 33, 2)
    local after = at + 46 + name_len + extra_len + comment_len
    if after > limit then return err("a damaged central directory", "invalid") end
    local var
    var, message, code = access:read_at(at + 46, name_len + extra_len)
    if not var then return nil, message, code end
    if #var < name_len + extra_len then return err("a damaged central directory", "invalid") end
    local made_by, flags, method = le(fixed, 5, 2), le(fixed, 9, 2), le(fixed, 11, 2)
    local e = {
        name = var:sub(1, name_len), _raw_name = var:sub(1, name_len),
        _flags = flags, _method = method, _crc = le(fixed, 17, 4), _csize = le(fixed, 21, 4),
        _usize = le(fixed, 25, 4), _offset = le(fixed, 43, 4), _os = math.floor(made_by / 256),
        _disk = le(fixed, 35, 2), _attr = le(fixed, 39, 4),
    }
    local fields = extras(var:sub(name_len + 1))
    local z64 = fields[1]
    if z64 then
        local p = 1
        for _, key in ipairs({"_usize", "_csize", "_offset"}) do
            if e[key] == 0xFFFFFFFF then
                if p + 7 > #z64 then return err(("%q: a damaged zip64 field"):format(e.name), "invalid") end
                local high = le(z64, p + 4, 4)
                if high >= 2 ^ 21 then return err("a number past 2^53", "unsupported") end
                e[key] = le(z64, p, 4) + high * 2 ^ 32
                p = p + 8
            end
        end
    end
    if e._disk ~= 0 and e._disk ~= 0xFFFF then return err("a multi-disk archive", "unsupported") end
    local mtime = dos_time(le(fixed, 15, 2), le(fixed, 13, 2))
    local ut = fields[0x5455]
    if ut and #ut >= 5 and ut:byte(1) % 2 == 1 then
        mtime = le(ut, 2, 4)
        if mtime >= 2 ^ 31 then mtime = mtime - 2 ^ 32 end
    end
    e.mtime = mtime
    local unix = e._os == 3 and math.floor(e._attr / 65536) or nil
    local kind = "file"
    if e.name:sub(-1) == "/" then
        kind = "dir"
    elseif unix and math.floor(unix / 4096) == 4 then        -- S_IFDIR
        kind = "dir"
        e.name = e.name .. "/"
    elseif unix and math.floor(unix / 4096) == 10 then       -- S_IFLNK
        kind = "symlink"
    end
    e.kind = kind
    e.size = kind == "file" and e._usize or 0
    if unix and unix % 4096 ~= 0 then
        e.mode = ("%03o"):format(unix % 4096)
    else
        e.mode = kind == "dir" and "755" or (kind == "symlink" and "777" or "644")
    end
    return e, after
end

-- The local header of `e`: where its data starts (0-based), checked against
-- the directory; or nil, message, code.
local function local_header(access, e, shift)
    local at = e._offset + shift
    local fixed, message, code = access:read_at(at, 30)
    if not fixed then return nil, message, code end
    if #fixed < 30 or fixed:sub(1, 4) ~= "PK\3\4" then
        return err(("%q: no local header where the directory says"):format(e.name), "invalid")
    end
    local flags, method = le(fixed, 7, 2), le(fixed, 9, 2)
    local name_len, extra_len = le(fixed, 27, 2), le(fixed, 29, 2)
    local var
    var, message, code = access:read_at(at + 30, name_len + extra_len)
    if not var then return nil, message, code end
    if var:sub(1, name_len) ~= e._raw_name then
        return err(("%q: the local header names another file"):format(e.name), "invalid")
    end
    if method ~= e._method or flags % 2 ~= e._flags % 2 or math.floor(flags / 8) % 2 ~= math.floor(e._flags / 8) % 2 then
        return err(("%q: the local header disagrees with the directory"):format(e.name), "invalid")
    end
    if math.floor(flags / 8) % 2 == 0 then
        local crc, csize, usize = le(fixed, 15, 4), le(fixed, 19, 4), le(fixed, 23, 4)
        local z64 = extras(var:sub(name_len + 1))[1]
        if z64 and usize == 0xFFFFFFFF and #z64 >= 8 then usize = le(z64, 1, 4) + le(z64, 5, 4) * 2 ^ 32 end
        if z64 and csize == 0xFFFFFFFF and #z64 >= 16 then csize = le(z64, 9, 4) + le(z64, 13, 4) * 2 ^ 32 end
        if crc ~= e._crc or csize ~= e._csize or usize ~= e._usize then
            return err(("%q: the local header disagrees with the directory"):format(e.name), "invalid")
        end
    end
    return at + 30 + name_len + extra_len
end

-- Finds the end record: the zip's facts, or nil, message, code.
local function end_record(access)
    local size = access.size
    if size < 22 then return err("not a zip archive (too short)", "invalid") end
    local from = math.max(0, size - TAIL)
    local tail, message, code = access:read_at(from, size - from)
    if not tail then return nil, message, code end
    local candidates = {}
    local at = #tail - 21
    while at >= 1 do
        if tail:sub(at, at + 3) == "PK\5\6" and at + 21 + le(tail, at + 20, 2) == #tail then
            candidates[#candidates + 1] = from + at - 1
        end
        at = at - 1
    end
    if #candidates == 0 then return err("not a zip archive (no end record)", "invalid") end
    local found = {}
    for _, pos in ipairs(candidates) do
        local rec = tail:sub(pos - from + 1, pos - from + 22)
        local z = {eocd = pos, disk = le(rec, 5, 2), cd_disk = le(rec, 7, 2), count_disk = le(rec, 9, 2),
                   count = le(rec, 11, 2), cd_size = le(rec, 13, 4), cd_offset = le(rec, 17, 4), cd_end = pos}
        -- zip64: its locator right before the end record
        if pos >= 20 then
            local loc = access:read_at(pos - 20, 20)
            if loc and loc:sub(1, 4) == "PK\6\7" then
                local z64_at = le(loc, 9, 4) + le(loc, 13, 4) * 2 ^ 32
                local rec64 = access:read_at(z64_at, 56)
                if not (rec64 and rec64:sub(1, 4) == "PK\6\6") and pos >= 76 then
                    z64_at = pos - 76                       -- a stub moved it: where it must be
                    rec64 = access:read_at(z64_at, 56)
                end
                if not (rec64 and #rec64 == 56 and rec64:sub(1, 4) == "PK\6\6") then
                    found[#found + 1] = {nil, "archive.zip: a damaged zip64 end record", "invalid"}
                    z = nil
                else
                    if le(rec64, 17, 4) ~= 0 or le(rec64, 21, 4) ~= 0 then z.disk = 1 end
                    local function n8(i)
                        local high = le(rec64, i + 4, 4)
                        if high >= 2 ^ 21 then return nil end
                        return le(rec64, i, 4) + high * 2 ^ 32
                    end
                    z.count, z.count_disk = n8(33), n8(25)
                    z.cd_size, z.cd_offset = n8(41), n8(49)
                    z.cd_end = z64_at
                    if not (z.count and z.cd_size and z.cd_offset and z.count_disk) then
                        found[#found + 1] = {nil, "archive.zip: a number past 2^53", "unsupported"}
                        z = nil
                    end
                end
            end
        end
        if z then
            if z.disk ~= 0 or z.cd_disk ~= 0 or z.count_disk ~= z.count then
                found[#found + 1] = {nil, "archive.zip: a multi-disk archive", "unsupported"}
            else
                z.shift = z.cd_end - z.cd_size - z.cd_offset
                if z.shift < 0 or z.cd_size < z.count * 46 then
                    found[#found + 1] = {nil, "archive.zip: a damaged end record", "invalid"}
                else
                    found[#found + 1] = {z}
                end
            end
        end
    end
    return found
end

local function parse(access, entries_max)
    local found, message, code = end_record(access)
    if not found then return nil, message, code end
    local last = {nil, "archive.zip: a damaged end record", "invalid"}
    for _, f in ipairs(found) do
        local z = f[1]
        if not z then
            last = f
        else
            if entries_max and z.count > entries_max then
                return err(("more than %d entries"):format(entries_max), "too_long")
            end
            local list, by_name = {}, {}
            local at, limit = z.cd_offset + z.shift, z.cd_end
            local failure
            for i = 1, z.count do
                local e, after, c = central_entry(access, at, limit)
                if not e then failure = {nil, after, c} break end
                at = after
                list[i] = e
            end
            if not failure and at ~= limit then
                failure = {err("a damaged central directory", "invalid")}
            end
            if not failure then
                -- names, local headers, data ranges
                local ranges = {}
                for _, e in ipairs(list) do
                    if by_name[e.name] then
                        return err(("%q twice in the directory"):format(e.name), "invalid")
                    end
                    by_name[e.name] = e
                end
                for _, e in ipairs(list) do
                    local start, m, c = local_header(access, e, z.shift)
                    if not start then return nil, m, c end
                    e._start = start
                    local stop = start + e._csize
                    if stop > z.cd_offset + z.shift then
                        return err(("%q: its data runs into the central directory"):format(e.name), "invalid")
                    end
                    ranges[#ranges + 1] = {e._offset + z.shift, stop}
                end
                table.sort(ranges, function(a, b) return a[1] < b[1] end)
                for i = 2, #ranges do
                    if ranges[i][1] < ranges[i - 1][2] then return err("overlapping entries", "invalid") end
                end
                return list, by_name
            end
            last = failure
        end
    end
    return last[1], last[2], last[3]
end

local function new_reader(access, opts, func)
    opts = options(opts, {max = true, entries = true}, func)
    local max, entries_max = limit_of(opts, "max", MAX, func), limit_of(opts, "entries", ENTRIES, func)
    local list, by_name, code = parse(access, entries_max)
    if not list then return nil, by_name, code end
    local self = setmetatable({access = access, list = list, by_name = by_name, at = 0, max = max, through = 0,
                               file = access.file}, Reader)
    for _, e in ipairs(list) do
        e._reader = self
        setmetatable(e, Entry)
        if e.kind == "symlink" then
            if e._usize > LINK_MAX then return err(("%q: a link target past %d bytes"):format(e.name, LINK_MAX), "invalid") end
            local target, message, c = e:read_all()
            if not target then return nil, message, c end
            e.link, e._read = target, nil
        end
    end
    return self
end

---The next entry in the directory's order, or `nil` at the end.
---@return std.archive.entry|nil
function Reader:next()
    self.at = self.at + 1
    return self.list[self.at]
end

---The entries, one per loop.
---@return fun(): std.archive.entry?
function Reader:entries()
    local i = 0
    return function()
        i = i + 1
        return self.list[i]
    end
end

---The entry named `name` (as stored), or `nil, message, "not_found"`.
---@param name string
---@return std.archive.entry|nil
---@return string? message
---@return string? code
function Reader:find(name)
    if type(name) ~= "string" then bad("reader:find", "name: a string expected") end
    local e = self.by_name[name]
    if not e then return err(("%q: no such entry"):format(name), "not_found") end
    return e
end

---Closes the file the reader opened (`zip.open`).
function Reader:close()
    if self.file then
        self.file:close()
        self.file = nil
    end
end

-- An entry's data, a piece at a time: its state while read.
local function start(self)
    local reader = self._reader
    if self.kind == "dir" then return {done = true} end
    if self._flags % 2 == 1 or math.floor(self._flags / 64) % 2 == 1 or math.floor(self._flags / 8192) % 2 == 1 then
        return nil, "archive.zip: " .. ("%q: encrypted"):format(self.name), "unsupported"
    end
    if math.floor(self._flags / 32) % 2 == 1 then
        return nil, "archive.zip: " .. ("%q: patched data"):format(self.name), "unsupported"
    end
    if self._method ~= 0 and self._method ~= 8 then
        return nil, "archive.zip: " .. ("%q: compression method %d"):format(self.name, self._method), "unsupported"
    end
    if reader.max and self._usize > reader.max - reader.through then
        return nil, "archive.zip: " .. ("%q: %d bytes, past what is left of max"):format(self.name, self._usize),
               "too_long"
    end
    reader.through = reader.through + self._usize
    return {pos = self._start, left = self._csize, produced = 0, crc = 0,
            dec = self._method == 8 and deflate.decompressor({max = false}) or nil, raw = "", from = 1}
end

local function finish_check(self, state)
    if state.dec then
        if not state.ended then return err(("%q: the compressed data ends early"):format(self.name), "invalid") end
    end
    if state.produced ~= self._usize then
        return err(("%q: %d bytes, not the %d its header says"):format(self.name, state.produced, self._usize), "invalid")
    end
    if state.crc ~= self._crc then return err(("%q: a wrong CRC-32"):format(self.name), "invalid") end
    state.done = true
    return true
end

---Up to `n` bytes of the entry's data, `nil` at its end, or `nil, message,
---code`. The size and CRC-32 are checked at the end.
---@param n integer
---@return string?
---@return string? message
---@return string? code
function Entry:read(n)
    if type(n) ~= "number" or n < 1 or n % 1 ~= 0 then error("archive.zip: entry:read: a positive size expected", 2) end
    local state = rawget(self, "_read")
    if not state then
        local message, code
        state, message, code = start(self)
        if not state then return nil, message, code end
        self._read = state
    end
    if state.failure then return nil, state.failure[1], state.failure[2] end
    local function failed(message, code)
        state.failure = {message, code}
        return nil, message, code
    end
    while not state.done do
        local access = self._reader.access
        if state.extra then
            local piece = state.extra
            if #piece > n then
                state.extra = piece:sub(n + 1)
                return piece:sub(1, n)
            end
            state.extra = nil
            return piece
        end
        if not state.dec then
            if state.left == 0 then
                local ok, message, code = finish_check(self, state)
                if not ok then return failed(message, code) end
                return nil
            end
            local piece, message, code = access:read_at(state.pos, math.min(n, state.left, source.CHUNK))
            if not piece then return failed(message, code) end
            if #piece == 0 then return failed("archive.zip: " .. ("%q: the data ends early"):format(self.name), "truncated") end
            state.pos, state.left = state.pos + #piece, state.left - #piece
            state.produced = state.produced + #piece
            state.crc = hash.crc32(piece, state.crc)
            if state.produced > self._usize then
                return failed("archive.zip: " .. ("%q: more data than its header says"):format(self.name), "invalid")
            end
            return piece
        end
        if state.from > #state.raw then
            if state.ended and state.left > 0 then
                return failed("archive.zip: " .. ("%q: data after the end of its compressed stream"):format(self.name),
                              "invalid")
            end
            if state.ended or state.left == 0 then
                local ok, message, code = finish_check(self, state)
                if not ok then return failed(message, code) end
                return nil
            end
            local piece, message, code = access:read_at(state.pos, math.min(state.left, source.CHUNK))
            if not piece then return failed(message, code) end
            if #piece == 0 then return failed("archive.zip: " .. ("%q: the data ends early"):format(self.name), "truncated") end
            state.pos, state.left = state.pos + #piece, state.left - #piece
            state.raw, state.from = piece, 1
        end
        if state.ended then
            return failed("archive.zip: " .. ("%q: data after the end of its compressed stream"):format(self.name),
                          "invalid")
        end
        local piece, next, status = state.dec:_step(state.raw, state.from)
        if not piece then return failed("archive.zip: " .. ("%q: "):format(self.name)
                                        .. next:gsub("^compress%.[%w.]+: ", ""), status) end
        local progress = next > state.from or #piece > 0
        state.from = next
        if status == "end" then state.ended = true
        elseif not progress and status ~= "input" then
            return failed("archive.zip: " .. ("%q: the compressed data cannot go on"):format(self.name), "invalid")
        end
        if #piece > 0 then
            state.produced = state.produced + #piece
            if state.produced > self._usize then
                return failed("archive.zip: " .. ("%q: more data than its header says"):format(self.name), "invalid")
            end
            state.crc = hash.crc32(piece, state.crc)
            if #piece > n then
                state.extra = piece:sub(n + 1)
                piece = piece:sub(1, n)
            end
            return piece
        end
    end
    return nil
end

---The entry's whole data, at most `opts.max` bytes (64 MiB; `false`: no
---limit), or `nil, message, code`.
---@param opts? {max?: integer|false}
---@return string?
---@return string? message
---@return string? code
function Entry:read_all(opts)
    opts = options(opts, {max = true}, "entry:read_all")
    local max = limit_of(opts, "max", READ_ALL, "entry:read_all")
    if max and self._usize > max then
        return err(("%q: %d bytes, more than %d"):format(self.name, self._usize, max), "too_long")
    end
    local out = {}
    while true do
        local piece, message, code = self:read(source.CHUNK)
        if not piece then
            if message then return nil, message, code end
            return table.concat(out)
        end
        out[#out + 1] = piece
    end
end

---A reader of a zip archive's bytes, or `nil, message, code`.
---
---```lua
---local r = assert(zip.reader(data))
---print(assert(assert(r:find("META-INF/MANIFEST.MF")):read_all()))
---```
---@param data string
---@param opts? {max?: integer|false, entries?: integer|false}
---@return std.archive.zip.reader|nil
---@return string? message
---@return string? code
function zip.reader(data, opts)
    if type(data) ~= "string" then
        error(("bad argument #1 to 'archive.zip.reader' (string expected, got %s)"):format(type(data)), 2)
    end
    return new_reader(string_access(data), opts, "reader")
end

---A reader of the zip archive at `path`, or `nil, message, code`.
---
---```lua
---local r = assert(zip.open("pkg.zip"))
---for entry in r:entries() do print(entry.name, entry.size) end
---r:close()
---```
---@param path string
---@param opts? {max?: integer|false, entries?: integer|false}
---@return std.archive.zip.reader|nil
---@return string? message
---@return string? code
function zip.open(path, opts)
    if type(path) ~= "string" then
        error(("bad argument #1 to 'archive.zip.open' (string expected, got %s)"):format(type(path)), 2)
    end
    local file, message, code = fs.open(path, "r")
    if not file then return nil, message, code end
    local access
    access, message, code = file_access(file)
    if not access then
        file:close()
        return nil, message, code
    end
    local r
    r, message, code = new_reader(access, opts, "open")
    if not r then file:close() end
    return r, message, code
end

return zip
