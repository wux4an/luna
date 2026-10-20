-- @std.compress: what its formats share (docs/specs/std-compress.md). Each
-- format is a module of its own, @std.compress.gzip, .zlib, .deflate,
-- .brotli and .zstd (src/std/compress/<format>.lua), over a part of the
-- native core per library (src/std/compress/{zlib,zstd,brotli}.c), so a
-- program carries only the libraries of the formats it requires. This
-- module is their common Lua (streams, options, the limit) and `detect`.

---@class std.compress
local compress = {}

-- What decompression may produce unless `max` says otherwise.
local MAX = 64 * 1024 * 1024
-- The most one C call produces.
local CHUNK = 65536

local LEVELS = {
    gzip = {0, 9, 6}, zlib = {0, 9, 6}, deflate = {0, 9, 6}, brotli = {0, 11, 6}, zstd = {1, 22, 3},
}

local function bad(func, message)
    error(("bad argument to '%s' (%s)"):format(func, message), 4)
end

local function check_data(data, func)
    if type(data) ~= "string" then
        error(("bad argument #1 to '%s' (string expected, got %s)"):format(func, type(data)), 3)
    end
end

local function options(opts, allowed, func)
    if opts == nil then return {} end
    if type(opts) ~= "table" then bad(func, "options: a table expected") end
    for key in pairs(opts) do
        if not allowed[key] then bad(func, ("unknown option '%s'"):format(tostring(key))) end
    end
    return opts
end

local function level_of(name, opts, func)
    local range = LEVELS[name]
    local level = opts.level
    if level == nil then return range[3] end
    if type(level) ~= "number" or level % 1 ~= 0 or level < range[1] or level > range[2] then
        bad(func, ("level: an integer from %d to %d expected, got %s"):format(range[1], range[2], tostring(level)))
    end
    return level
end

local function max_of(opts, func)
    local max = opts.max
    if max == nil then return MAX end
    if max == false then return nil end
    if type(max) ~= "number" or max % 1 ~= 0 or max < 1 then
        bad(func, "max: a positive integer or false expected, got " .. tostring(max))
    end
    return max
end

-- Streams ---------------------------------------------------------------------------

---A stream that compresses or decompresses a piece at a time.
---@class std.compress.stream
---@field package core any the core part's stream (at_end, close, run)
---@field package name string
---@field package decompressing boolean
---@field package max integer?
---@field package produced integer
---@field package failure table?
---@field package ended boolean?
local Stream = {}
Stream.__index = Stream

local function new_stream(format, decompressing, level, max)
    return setmetatable({core = format.open(not decompressing, level), name = format.name,
                         decompressing = decompressing, max = max, produced = 0}, Stream)
end

local function failed(self, func, message, code)
    self.failure = {("compress.%s.%s: %s"):format(self.name, func, (message:gsub("^compress: ", ""))), code}
    return nil, self.failure[1], code
end

-- Feeds `data` with `op` until it is all consumed and, for flush and
-- finish, until the stream has nothing more to give: the output, gathered
-- in a list of pieces (never one growing string), or nil, message, code.
local function run(self, data, op, func)
    if self.failure then return nil, self.failure[1], self.failure[2] end
    if self.ended and #data > 0 then
        return failed(self, func, "data after the end of the stream", "invalid")
    end
    local out, from = {}, 1
    while true do
        local limit = CHUNK
        if self.max then limit = math.min(CHUNK, self.max - self.produced + 1) end
        local piece, next, status = self.core:run(data, from, op, limit)
        if not piece then return failed(self, func, next, status) end
        if #piece > 0 then
            self.produced = self.produced + #piece
            if self.max and self.produced > self.max then
                return failed(self, func, ("more than %d bytes"):format(self.max), "too_long")
            end
            out[#out + 1] = piece
        end
        local progress = next > from or #piece > 0
        from = next
        if status == "end" then
            self.ended = true
            if from <= #data then return failed(self, func, "data after the end of the stream", "invalid") end
            break
        elseif status == "input" then
            if from > #data then break end
            if not progress then return failed(self, func, "the stream cannot go on", "invalid") end
        end
    end
    return table.concat(out)
end

---Compresses or decompresses `data`: what it could produce so far (maybe
---`""`), or `nil, message, code` (`"invalid"`, `"too_long"`).
---@param data string
---@return string|nil out
---@return string? message
---@return string? code
function Stream:write(data)
    check_data(data, "write")
    if self.finished then error(("compress.%s: the stream is finished"):format(self.name), 2) end
    return run(self, data, "process", "write")
end

---A compressor's: everything given so far, decodable at once (for data
---that streams: a response, events).
---@return string|nil out
---@return string? message
---@return string? code
function Stream:flush()
    if self.finished then error(("compress.%s: the stream is finished"):format(self.name), 2) end
    if self.decompressing then return "" end
    return run(self, "", "flush", "flush")
end

---Ends the stream: a compressor's last bytes; a decompressor's check that
---the stream ended (`"truncated"` if it did not).
---@return string|nil out
---@return string? message
---@return string? code
function Stream:finish()
    if self.finished then error(("compress.%s: the stream is finished"):format(self.name), 2) end
    local out, message, code = run(self, "", "finish", "finish")
    self.finished = true
    if not out then return nil, message, code end
    if self.decompressing and not self.core:at_end() then
        return failed(self, "finish", "the data ended before the stream did", "truncated")
    end
    self.core:close()
    return out
end

-- For @std code only (@std.archive reads archives of any size through a
-- decompressor; not part of the API): one call into the core, so at most
-- 64 KiB out however much one write of `data` would give. Returns the
-- piece (maybe ""), the first position of `data` not consumed, and the
-- core's status: "input" (give it more), "output" (call again) or "end";
-- or nil, message, code. `max` counts as in write.
---@package
---@param data string
---@param from integer
---@return string|nil piece
---@return integer|string next
---@return string status
function Stream:_step(data, from)
    if self.failure then return nil, self.failure[1], self.failure[2] end
    local limit = CHUNK
    if self.max then limit = math.min(CHUNK, self.max - self.produced + 1) end
    local piece, next, status = self.core:run(data, from, "process", limit)
    if not piece then return failed(self, "write", next, status) end
    self.produced = self.produced + #piece
    if self.max and self.produced > self.max then
        return failed(self, "write", ("more than %d bytes"):format(self.max), "too_long")
    end
    if status == "end" then self.ended = true end
    return piece, next, status
end

-- Formats -------------------------------------------------------------------------

---One format: one-shot functions and streams, called with a dot
---(`gzip.compress(data)`).
---
---`compress(data, opts?)`: `data` compressed (`opts.level`).
---`decompress(data, opts?)`: at most `opts.max` bytes (64 MiB; `false`: no
---limit), or `nil, message, code` (`"invalid"`, `"truncated"`, `"too_long"`).
---`compressor(opts?)`, `decompressor(opts?)`: streams, a piece at a time.
---`version()`: the version of the format's library (`"1.3.2"`).
---@class std.compress.format
---@field compress fun(data: string, opts?: {level?: integer}): string
---@field decompress fun(data: string, opts?: {max?: integer|false}): out: string|nil, message: string?, code: string?
---@field compressor fun(opts?: {level?: integer}): std.compress.stream
---@field decompressor fun(opts?: {max?: integer|false}): std.compress.stream
---@field version fun(): string

-- The functions behind a format's table, each given the format's state
-- first (compress._format binds it).
---@class std.compress.format_state
---@field package name string
---@field package open fun(compressing: boolean, level: integer?): any
---@field package library_version fun(): string
local Format = {}
Format.__index = Format

local COMPRESS = {level = true}
local DECOMPRESS = {max = true}

---Compresses `data` (`opts.level`).
---@param data string
---@param opts? {level?: integer}
---@return string
function Format:compress(data, opts)
    check_data(data, "compress")
    local stream = new_stream(self, false, level_of(self.name, options(opts, COMPRESS, "compress"), "compress"))
    local out = assert(run(stream, data, "finish", "compress"))
    stream.core:close()
    return out
end

---Decompresses `data`: at most `opts.max` bytes (64 MiB; `false`: no
---limit), or `nil, message, code` (`"invalid"`, `"truncated"`,
---`"too_long"`).
---@param data string
---@param opts? {max?: integer|false}
---@return string|nil out
---@return string? message
---@return string? code
function Format:decompress(data, opts)
    check_data(data, "decompress")
    local stream = new_stream(self, true, nil, max_of(options(opts, DECOMPRESS, "decompress"), "decompress"))
    local out, message, code = run(stream, data, "finish", "decompress")
    if out and not stream.core:at_end() then
        out, message, code = failed(stream, "decompress", "the data ended before the stream did", "truncated")
    end
    stream.core:close()
    if not out then return nil, message, code end
    return out
end

---A stream that compresses a piece at a time.
---@param opts? {level?: integer}
---@return std.compress.stream
function Format:compressor(opts)
    return new_stream(self, false, level_of(self.name, options(opts, COMPRESS, "compressor"), "compressor"))
end

---A stream that decompresses a piece at a time, at most `opts.max` bytes
---in all (64 MiB; `false`: no limit).
---@param opts? {max?: integer|false}
---@return std.compress.stream
function Format:decompressor(opts)
    return new_stream(self, true, nil, max_of(options(opts, DECOMPRESS, "decompressor"), "decompressor"))
end

---The version of the format's library (`"1.3.2"`).
---@return string
function Format:version()
    return self.library_version()
end

-- For the format modules only (@std.compress.gzip…; not part of the API):
-- a format's table, its functions called with a dot (gzip.compress(data)).
-- `open(compressing, level)` makes a stream of the core's part; `version`
-- gives the library's version.
---@package
---@return std.compress.format
function compress._format(name, open, version)
    local t = {name = name, open = open, library_version = version}
    local api = {}
    for method, fn in pairs(Format) do
        if method ~= "__index" then api[method] = function(...) return fn(t, ...) end end
    end
    return api
end

---Which format `data` starts with: `"gzip"`, `"zlib"`, `"zstd"`, or `nil`
---(brotli has no magic number).
---
---```lua
---if compress.detect(body) == "gzip" then
---    body = assert(require("@std.compress.gzip").decompress(body))
---end
---```
---@param data string
---@return "gzip"|"zlib"|"zstd"|nil
function compress.detect(data)
    check_data(data, "detect")
    local a, b, c, d = data:byte(1, 4)
    if a == 0x1f and b == 0x8b then return "gzip" end
    if a == 0x28 and b == 0xb5 and c == 0x2f and d == 0xfd then return "zstd" end
    if a and b and a % 16 == 8 and math.floor(a / 16) <= 7 and (a * 256 + b) % 31 == 0 then return "zlib" end
    return nil
end

return compress
