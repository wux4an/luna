-- @std.archive.tar: tar archives, POSIX ustar and pax, GNU's long names
-- and base-256 numbers read; plain, gzip or zstd; over a path, a string or
-- any stream (docs/specs/std-archive.md).
local fs = require("@std.fs")
local gzip = require("@std.compress.gzip")
local source = require("@std.archive.internal.source")
local zstd = require("@std.compress.zstd")

---@class std.archive.tar
local tar = {}

local BLOCK = 512
local MAX = 1024 * 1024 * 1024
local ENTRIES = 100000
local READ_ALL = 64 * 1024 * 1024
-- A pax record set and a GNU long name are held whole: at most this much.
local PAX_MAX = 1024 * 1024
local NAME_MAX = 64 * 1024

local ZERO = ("\0"):rep(BLOCK)

local function bad(func, message, level)
    error(("bad argument to 'archive.tar.%s' (%s)"):format(func, message), (level or 2) + 1)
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

local function mode_string(mode) return ("%03o"):format(mode % 4096) end

-- Reading ----------------------------------------------------------------------------

---An entry of an archive.
---@class std.archive.entry
---@field name string the path inside the archive (a directory's ends with "/")
---@field kind "file"|"dir"|"symlink"|"hardlink"|"other"
---@field size integer the data's size (0 but for files)
---@field mode string the permission bits, as @std.fs ("644")
---@field mtime integer seconds since the epoch (UTC)
---@field link string? a link's target
---@field err string? set on the item `entries()` yields for a failure
---@field code string? its code
---@field package _state table
---@field package _reader std.archive.tar.reader
local Entry = {}
Entry.__index = Entry

---A tar reader: entries one after the other.
---@class std.archive.tar.reader
---@field package src std.archive.source
---@field package file std.fs.file?
---@field package max integer?
---@field package through integer
---@field package entries_max integer?
---@field package headers integer
---@field package current table?
---@field package global table
---@field package failure table?
---@field package finished boolean?
---@field package compressed boolean
local Reader = {}
Reader.__index = Reader

local function fail(self, message, code)
    self.failure = {("archive.tar: %s"):format(message), code}
    return nil, self.failure[1], code
end

local function input_fail(self, message, code)
    if code == "truncated" or code == "invalid" or code == "too_long" then
        return fail(self, (message:gsub("^compress%.[%w.]+: ", "")), code)
    end
    self.failure = {message, code}
    return nil, message, code
end

-- Moves past the rest of the current entry's data and its padding.
local function leave(self)
    local cur = self.current
    if not cur then return true end
    self.current = nil
    cur.state.gone = true
    local left = cur.state.left + cur.state.padding
    while left > 0 do
        local piece, message, code = self.src:some(math.min(left, source.CHUNK))
        if not piece then
            if message then return input_fail(self, message, code) end
            return fail(self, "the data ends inside an entry", "truncated")
        end
        left = left - #piece
    end
    return true
end

-- Reads `size` bytes of a meta entry (pax records, a GNU long name) and
-- its padding, at most `max`.
local function meta_data(self, size, max, what)
    if size > max then return fail(self, ("%s of %d bytes (at most %d)"):format(what, size, max), "too_long") end
    local data, message, code = self.src:need(size)
    if data == false then data, message, code = nil, "the data ends inside an entry", "truncated" end
    if not data then return input_fail(self, message, code) end
    local padding = (BLOCK - size % BLOCK) % BLOCK
    if padding > 0 then
        local pad, m, c = self.src:need(padding)
        if pad == false then pad, m, c = nil, "the data ends inside an entry", "truncated" end
        if not pad then return input_fail(self, m, c) end
    end
    return data
end

-- pax records: "<length> <key>=<value>\n", the length covering the whole
-- record. A table of them, or nil, message.
local function pax_records(data)
    local records, at = {}, 1
    while at <= #data do
        local digits = data:match("^(%d+) ", at)
        if not digits or #digits > 9 then return nil, "a malformed pax record" end
        local length = source.decimal(digits)
        if not length or length < #digits + 4 or at + length - 1 > #data then return nil, "a malformed pax record" end
        local record = data:sub(at + #digits + 1, at + length - 1)
        if record:sub(-1) ~= "\n" then return nil, "a malformed pax record" end
        local key, value = record:match("^([^=]+)=(.*)\n$")
        if not key then return nil, "a malformed pax record" end
        records[key] = value
        at = at + length
    end
    return records
end

-- The fields a pax record set gives an entry. A table, or nil, message, code.
local function pax_fields(records, global)
    local fields = {}
    for key, value in pairs(records) do
        if key:find("^GNU%.sparse%.") then return nil, "a GNU sparse file", "unsupported" end
        if key == "mtime" then
            local n, message, code = source.decimal(value, true, true)
            if not n then return nil, "pax mtime: " .. message, code end
            fields.mtime = n
        elseif not global then
            if key == "size" then
                local n, message, code = source.decimal(value)
                if not n then return nil, "pax size: " .. message, code end
                fields.size = n
            elseif key == "path" then
                if value == "" or #value > NAME_MAX or value:find("%z") then return nil, "a malformed pax path", "invalid" end
                fields.path = value
            elseif key == "linkpath" then
                if #value > NAME_MAX or value:find("%z") then return nil, "a malformed pax linkpath", "invalid" end
                fields.linkpath = value
            end
        end
    end
    return fields
end

local function cstring(field) return (field:match("^[^%z]*")) end

local KINDS = {["0"] = "file", ["\0"] = "file", ["7"] = "file", ["1"] = "hardlink", ["2"] = "symlink",
               ["5"] = "dir", ["D"] = "dir", ["3"] = "other", ["4"] = "other", ["6"] = "other"}

-- The header's checksum: the sum of its bytes with the checksum field as
-- spaces, unsigned or (old tars) signed.
local function checksum_ok(block)
    local stored = source.octal(block:sub(149, 156))
    if not stored then return false end
    local unsigned, signed = 0, 0
    for i = 1, BLOCK do
        local b = (i >= 149 and i <= 156) and 32 or block:byte(i)
        unsigned = unsigned + b
        signed = signed + (b >= 128 and b - 256 or b)
    end
    return stored == unsigned or stored == signed
end

---The next entry, `nil` at the end of the archive, or `nil, message,
---code`. What was left of the previous entry's data is skipped.
---
---```lua
---while true do
---    local entry = assert(r:next())    -- (nil at the end: assert would raise; check first)
---end
---```
---@return std.archive.entry|nil entry
---@return string? message
---@return string? code
function Reader:next()
    if self.failure then return nil, self.failure[1], self.failure[2] end
    if self.finished then return nil end
    local ok, message, code = leave(self)
    if not ok then return nil, message, code end
    local pending = {}       -- pax x fields and GNU long names for the next entry
    local meta = false
    while true do
        self.headers = self.headers + 1
        if self.entries_max and self.headers > self.entries_max then
            return fail(self, ("more than %d headers"):format(self.entries_max), "too_long")
        end
        local block
        block, message, code = self.src:need(BLOCK)
        if block == false then return fail(self, "the data ends before the end of the archive", "truncated") end
        if not block then return input_fail(self, message, code) end
        if block == ZERO then
            if meta then return fail(self, "extended headers with no entry after them", "invalid") end
            self.finished = true
            if self.compressed then
                ok, message, code = self.src:drain(self.max and self.max - self.through)
                if not ok then return input_fail(self, message, code) end
            end
            return nil
        end
        if not checksum_ok(block) then return fail(self, "a header with a wrong checksum", "invalid") end
        local size
        size, message, code = source.octal(block:sub(125, 136))
        if not size then return fail(self, "size: " .. message, code) end
        local type = block:sub(157, 157)
        if type == "x" or type == "g" then
            local data
            data, message, code = meta_data(self, size, PAX_MAX, "a pax record set")
            if not data then return nil, message, code end
            local records
            records, message = pax_records(data)
            if not records then return fail(self, message, "invalid") end
            local fields
            fields, message, code = pax_fields(records, type == "g")
            if not fields then return fail(self, message, code) end
            for k, v in pairs(fields) do
                if type == "g" then self.global[k] = v else pending[k] = v end
            end
            meta = true
        elseif type == "L" or type == "K" then
            local data
            data, message, code = meta_data(self, size, NAME_MAX, "a GNU long name")
            if not data then return nil, message, code end
            data = cstring(data)
            if type == "L" then pending.long_name = data else pending.long_link = data end
            meta = true
        elseif type == "S" or type == "M" or type == "N" then
            return fail(self, ("a GNU %s entry"):format(type == "S" and "sparse" or "multi-volume"), "unsupported")
        else
            local mode, mtime
            mode, message, code = source.octal(block:sub(101, 108))
            if not mode then return fail(self, "mode: " .. message, code) end
            mtime, message, code = source.octal(block:sub(137, 148))
            if not mtime then return fail(self, "mtime: " .. message, code) end
            local magic, version = block:sub(258, 263), block:sub(264, 265)
            local name = cstring(block:sub(1, 100))
            if magic == "ustar\0" and version == "00" then
                local prefix = cstring(block:sub(346, 500))
                if prefix ~= "" then name = prefix .. "/" .. name end
            end
            name = pending.path or pending.long_name or name
            local link = pending.linkpath or pending.long_link or cstring(block:sub(158, 257))
            size = pending.size or size
            mtime = pending.mtime or self.global.mtime or mtime
            local kind = KINDS[type] or "file"
            if (type == "0" or type == "\0") and name:sub(-1) == "/" then kind = "dir" end
            if kind == "dir" and name:sub(-1) ~= "/" then name = name .. "/" end
            if name == "" then return fail(self, "an entry with no name", "invalid") end
            if self.max and size > self.max - self.through then
                return fail(self, ("an entry of %d bytes, past what is left of max"):format(size), "too_long")
            end
            self.through = self.through + size
            local state = {left = size, padding = (BLOCK - size % BLOCK) % BLOCK}
            if type == "V" then
                self.current = {state = state}
                ok, message, code = leave(self)
                if not ok then return nil, message, code end
                pending, meta = {}, false
            else
                local entry = setmetatable({name = name, kind = kind, size = kind == "file" and size or 0,
                                            mode = mode_string(mode), mtime = math.floor(mtime),
                                            link = (kind == "symlink" or kind == "hardlink") and link or nil,
                                            _state = state, _reader = self}, Entry)
                self.current = {state = state}
                return entry
            end
        end
    end
end

---The entries, one per loop (outside a task; in a task call `next`). A
---failure is yielded as an entry carrying `err` and `code`, then the loop
---ends.
---
---```lua
---for entry in r:entries() do
---    if entry.err then error(entry.err) end
---    print(entry.name, entry.size)
---end
---```
---@return fun(): std.archive.entry?
function Reader:entries()
    local done = false
    return function()
        if done then return nil end
        local entry, message, code = self:next()
        if entry then return entry end
        done = true
        if message then return {err = message, code = code} end
        return nil
    end
end

---Closes the file the reader opened (`tar.open`); a stream given to
---`tar.reader` is the caller's to close.
function Reader:close()
    if self.file then
        self.file:close()
        self.file = nil
    end
end

local function check_entry(self, func)
    local state = rawget(self, "_state")
    if not state then error(("archive.tar: entry:%s: not an entry of a reader"):format(func), 3) end
    if state.gone then error(("archive.tar: entry:%s: the reader moved past this entry"):format(func), 3) end
    return state
end

---Up to `n` bytes of the entry's data, `nil` at its end, or `nil, message,
---code`.
---@param n integer
---@return string?
---@return string? message
---@return string? code
function Entry:read(n)
    local state = check_entry(self, "read")
    if type(n) ~= "number" or n < 1 or n % 1 ~= 0 then error("archive.tar: entry:read: a positive size expected", 2) end
    local reader = self._reader
    if reader.failure then return nil, reader.failure[1], reader.failure[2] end
    if self.kind ~= "file" or state.left == 0 then return nil end
    local piece, message, code = reader.src:some(math.min(n, state.left, source.CHUNK))
    if not piece then
        if message then return input_fail(reader, message, code) end
        return fail(reader, "the data ends inside an entry", "truncated")
    end
    state.left = state.left - #piece
    return piece
end

---The entry's whole data, at most `opts.max` bytes (64 MiB; `false`: no
---limit), or `nil, message, code`.
---@param opts? {max?: integer|false}
---@return string?
---@return string? message
---@return string? code
function Entry:read_all(opts)
    check_entry(self, "read_all")
    opts = options(opts, {max = true}, "entry:read_all")
    local max = limit_of(opts, "max", READ_ALL, "entry:read_all")
    if max and self.size > max then
        return nil, ("archive.tar: %q: %d bytes, more than %d"):format(self.name, self.size, max), "too_long"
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

local READER = {compression = true, max = true, entries = true}
local COMPRESSIONS = {gzip = gzip, zstd = zstd, none = true}

local function new_reader(src, file, opts, func)
    opts = options(opts, READER, func)
    local compression = opts.compression
    if compression ~= nil and not COMPRESSIONS[compression] then
        bad(func, ("compression: \"gzip\", \"zstd\" or \"none\" expected, got %s"):format(tostring(compression)), 2)
    end
    local self = setmetatable({src = src, file = file, max = limit_of(opts, "max", MAX, func),
                               entries_max = limit_of(opts, "entries", ENTRIES, func), through = 0, headers = 0,
                               global = {}, compressed = false}, Reader)
    if compression == nil then
        local head, message, code = src:need(6)
        if head == nil and code ~= "truncated" then
            self.failure = {message, code}
            return self
        end
        head = head or ""
        src.pos = 1        -- need consumed it: give it back (the buffer still holds it)
        if head:sub(1, 2) == "\31\139" then compression = "gzip"
        elseif head:sub(1, 4) == "\40\181\47\253" then compression = "zstd"
        elseif head:sub(1, 3) == "BZh" then
            fail(self, "bzip2 compression", "unsupported")
        elseif head:sub(1, 6) == "\253" .. "7zXZ\0" then
            fail(self, "xz compression", "unsupported")
        end
    end
    if compression == "gzip" or compression == "zstd" then
        local raw = src
        self.src = source.new(source.decompressing(function()
            local piece, message, code = raw:some(source.CHUNK)
            return piece, message, code
        end, COMPRESSIONS[compression]))
        self.compressed = true
    end
    return self
end

---A reader of `data`: an archive's bytes, or any object with `read(n)`
---(a file, a connection, an HTTP body). Compression (gzip, zstd) is
---detected from the first bytes unless `opts.compression` says.
---
---```lua
---local r = assert(tar.reader(res))   -- a streamed HTTP response
---while true do
---    local entry, err = r:next()
---    if not entry then assert(not err, err) break end
---    print(entry.name)
---end
---```
---@param data string|{read: fun(self: any, n: integer): string?, string?, string?}
---@param opts? {compression?: "gzip"|"zstd"|"none", max?: integer|false, entries?: integer|false}
---@return std.archive.tar.reader
function tar.reader(data, opts)
    local src
    if type(data) == "string" then
        src = source.of_string(data)
    elseif (type(data) == "table" or type(data) == "userdata") and data.read then
        src = source.new(source.reading(data))
    else
        error(("bad argument #1 to 'archive.tar.reader' (string or stream expected, got %s)"):format(type(data)), 2)
    end
    return new_reader(src, nil, opts, "reader")
end

---A reader of the archive at `path`, or `nil, message, code`.
---
---```lua
---local r = assert(tar.open("release.tar.gz"))
---for entry in r:entries() do print(entry.name) end
---r:close()
---```
---@param path string
---@param opts? {compression?: "gzip"|"zstd"|"none", max?: integer|false, entries?: integer|false}
---@return std.archive.tar.reader|nil
---@return string? message
---@return string? code
function tar.open(path, opts)
    if type(path) ~= "string" then
        error(("bad argument #1 to 'archive.tar.open' (string expected, got %s)"):format(type(path)), 2)
    end
    local file, message, code = fs.open(path, "r")
    if not file then return nil, message, code end
    return new_reader(source.new(source.reading(file)), file, opts, "open")
end

return tar
