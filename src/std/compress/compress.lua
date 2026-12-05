-- Compresses and decompresses strings as gzip, zlib, deflate, brotli or zstd,
-- in one call or a piece at a time with streams.
--
-- Each format is a module of its own: [`@std.compress.gzip`],
-- [`@std.compress.zlib`], [`@std.compress.deflate`], [`@std.compress.brotli`]
-- and [`@std.compress.zstd`]. Decompression produces at most 64 MiB unless
-- `max` says otherwise, so a small input cannot exhaust memory. A damaged or
-- truncated input returns `nil, message, code`. A streaming compressor
-- buffers what it is written: its output comes out with a later write, with
-- `flush` or with `finish` (see [`stream`]).
--
-- # Examples
--
-- ```lua
-- local gzip = require("@std.compress.gzip")
-- local packed = gzip.compress("hello")
-- gzip.decompress(packed) --> "hello"
-- ```
--
-- # Topics
--
-- ## Telling formats apart
-- - [`detect`]
--
-- ## Formats and streams
-- - [`format`]
-- - [`stream`]

-- The formats' common Lua: streams, options and the limit, and `detect`.
-- Each format's functions are made by `_format`. The parts of the native core
-- are one per library (src/std/compress/{zlib,zstd,brotli}.c), so a program
-- carries only the libraries of the formats it requires
-- (internals/specs/std-compress.md).

---@class std.compress
local compress = {}

-- What decompression may produce unless `max` says otherwise.
local MAX = 64 * 1024 * 1024
-- The most one C call produces.
local CHUNK = 65536

local LEVELS = {
  gzip = { 0, 9, 6 }, zlib = { 0, 9, 6 }, deflate = { 0, 9, 6 }, brotli = { 0, 11, 6 }, zstd = { 1, 22, 3 },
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
---
--- Feed it pieces with [`stream:write`], then end it with [`stream:finish`]:
--- the output of the calls, in order, is the whole result. A stream belongs
--- to the Lua state that made it, and it never waits.
---
--- When the output comes out is up to the codec. A compressor **buffers**
--- what it is given until it has a block to emit, so `write` often returns
--- `""` and the output arrives with a later write, with [`stream:flush`]
--- (everything so far, decodable at once) or, at the latest, with
--- [`stream:finish`], which returns the last bytes. Keep every piece that a
--- call returns. A decompressor returns what it can decode of the input it
--- has, which may be nothing until a whole block has come in.
---
--- # Examples
---
--- ```lua
--- local gzip = require("@std.compress.gzip")
--- local enc = gzip.compressor()
--- local packed = assert(enc:write("hello ")) .. assert(enc:write("world")) .. assert(enc:finish())
--- gzip.decompress(packed) --> "hello world"
--- ```
---
--- Compressing and decompressing in pieces, with zstd, which keeps the
--- small writes until `flush` or `finish`:
---
--- ```lua
--- local zstd = require("@std.compress.zstd")
--- local enc = zstd.compressor()
--- enc:write("hello ") --> ""
--- enc:write("world") --> ""
--- local packed = assert(enc:finish()) -- all of the output comes out here
--- local dec = zstd.decompressor()
--- local text = {}
--- for i = 1, #packed, 8 do -- the compressed data arrives in pieces of 8 bytes
---   text[#text + 1] = assert(dec:write(packed:sub(i, i + 7)))
--- end
--- text[#text + 1] = assert(dec:finish()) -- "" for a decompressor: it only checks the end
--- table.concat(text) --> "hello world"
--- ```
---
--- `flush` makes the output so far available without ending the stream:
---
--- ```lua
--- local zstd = require("@std.compress.zstd")
--- local enc = zstd.compressor()
--- assert(enc:write("event 1\n")) --> ""
--- local part = assert(enc:flush()) -- a reader can decode this now
--- #part > 0 --> true
--- zstd.decompressor():write(part) --> "event 1\n"
--- ```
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
  return setmetatable({
    core = format.open(not decompressing, level),
    name = format.name,
    decompressing = decompressing,
    max = max,
    produced = 0,
  }, Stream)
end

local function failed(self, func, message, code)
  self.failure = { ("compress.%s.%s: %s"):format(self.name, func, (message:gsub("^compress: ", ""))), code }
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

--- Feeds `data` to the stream and returns the output it has so far.
---
--- The output can be `""`: a compressor keeps data until it has enough to emit,
--- and gives it back with a later `write`, [`stream:flush`] or [`stream:finish`].
---
--- # Examples
---
--- ```lua
--- # local gzip = require("@std.compress.gzip")
--- local enc = gzip.compressor()
--- local out = assert(enc:write("hello")) .. assert(enc:finish())
--- gzip.decompress(out) --> "hello"
--- ```
---
--- With a limit, a decompressor fails when its output passes it:
---
--- ```lua
--- # local gzip = require("@std.compress.gzip")
--- local small = gzip.decompressor({max = 4})
--- local _, _, code = small:write(gzip.compress("hello world"))
--- code --> "too_long"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the data is damaged, or it comes after the end of the stream.
--- - `too_long`: the output of a decompressor passes its `max`.
---
--- # Raises
---
--- Raises if the stream is finished.
---@param data string the data to feed, a piece at a time
---@return string|nil out the output so far, maybe `""`
---@return string? message why it failed
---@return string? code `invalid` or `too_long`, see Errors
function Stream:write(data)
  check_data(data, "write")
  if self.finished then error(("compress.%s: the stream is finished"):format(self.name), 2) end
  return run(self, data, "process", "write")
end

--- Emits everything given so far, decodable at once.
---
--- Use it for data that streams, such as a response, or events that a reader
--- must see before the stream ends. A decompressor returns `""`.
---
--- # Examples
---
--- ```lua
--- # local gzip = require("@std.compress.gzip")
--- local enc = gzip.compressor()
--- local dec = gzip.decompressor()
--- local out = assert(enc:write("hello")) .. assert(enc:flush())
--- assert(dec:write(out)) --> "hello"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` if the stream has failed, with the failure
--- that [`stream:write`] reports.
---
--- # Raises
---
--- Raises if the stream is finished.
---@return string|nil out everything so far, decodable at once
---@return string? message why it failed
---@return string? code `invalid` or `too_long`, see Errors
function Stream:flush()
  if self.finished then error(("compress.%s: the stream is finished"):format(self.name), 2) end
  if self.decompressing then return "" end
  return run(self, "", "flush", "flush")
end

--- Ends the stream: returns a compressor's last bytes, or checks that a
--- decompressor's data ended with its stream.
---
--- # Examples
---
--- ```lua
--- # local gzip = require("@std.compress.gzip")
--- local dec = gzip.decompressor()
--- assert(dec:write(gzip.compress("hello"):sub(1, 10)))
--- local _, _, code = dec:finish()
--- code --> "truncated"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `truncated`: a decompressor's data ends before its stream does.
--- - `invalid` or `too_long`: the data failed before, as [`stream:write`] reports.
---
--- # Raises
---
--- Raises if the stream is finished.
---@return string|nil out the last bytes, or `""` for a decompressor
---@return string? message why it failed
---@return string? code `truncated`, `invalid` or `too_long`, see Errors
function Stream:finish()
  if self.finished then error(("compress.%s: the stream is finished"):format(self.name), 2) end
  local out, message, code = run(self, "", "finish", "finish")
  ---@private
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

--- One compression format: one-shot functions and streams, called with a dot.
---
--- Each format module, such as [`@std.compress.gzip`], has these functions.
--- Options are a table, and each option has a default:
---
--- - `compress(data, opts?)` compresses `data`; `opts.level` sets the speed against size.
--- - `decompress(data, opts?)` decompresses `data`; `opts.max` limits its output.
--- - `compressor(opts?)` and `decompressor(opts?)` make streams, a piece at a time.
--- - `version()` returns the version of the format's library.
---
--- # Examples
---
--- ```lua
--- local gzip = require("@std.compress.gzip")
--- gzip.decompress(gzip.compress("hello")) --> "hello"
--- ```
---
--- # Notes
---
--- - Decompression stops at 64 MiB unless `max` says otherwise; `false` means no limit.
---@class std.compress.format
--- Compresses `data`, at `opts.level`: the format's default level when it is nil.
---
--- # Examples
---
--- ```lua
--- # local format = require("@std.compress.gzip")
--- format.decompress(format.compress("hello")) --> "hello"
--- ```
---
--- # Raises
---
--- Raises if `data` is not a string, or `opts.level` is not an integer in the
--- format's range.
---@field compress fun(data: string, opts?: std.compress.compress_options): string
--- Decompresses `data`, at most `opts.max` bytes: 64 MiB by default, and `false` means no limit.
---
--- # Examples
---
--- ```lua
--- # local format = require("@std.compress.gzip")
--- local text, message, code = format.decompress(format.compress(string.rep("a", 100)), {max = 10})
--- code --> "too_long"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the data is damaged.
--- - `truncated`: the data ends before its stream does.
--- - `too_long`: the output is longer than `opts.max`.
---@field decompress fun(data: string, opts?: std.compress.decompress_options): out: string|nil, message: string?, code: string?
--- Returns a stream that compresses a piece at a time.
---
--- # Examples
---
--- ```lua
--- # local format = require("@std.compress.gzip")
--- local enc = format.compressor()
--- local packed = assert(enc:write("hello ")) .. assert(enc:write("world")) .. assert(enc:finish())
--- format.decompress(packed) --> "hello world"
--- ```
---@field compressor fun(opts?: std.compress.compress_options): std.compress.stream
--- Returns a stream that decompresses a piece at a time, with the limit `opts.max`.
---
--- # Examples
---
--- ```lua
--- # local format = require("@std.compress.gzip")
--- local dec = format.decompressor()
--- assert(dec:write(format.compress("hello"))) --> "hello"
--- ```
---@field decompressor fun(opts?: std.compress.decompress_options): std.compress.stream
--- Returns the version of the format's library, as text.
---
--- # Examples
---
--- ```lua
--- # local format = require("@std.compress.gzip")
--- type(format.version()) --> "string"
--- ```
---@field version fun(): string

--- The state behind a format's functions: each one takes it first.
---
--- Internal. A format module, such as [`@std.compress.gzip`], has these
--- functions with the state bound: use the module instead.
---@class std.compress.format_state
---@field package name string
---@field package open fun(compressing: boolean, level: integer?): any
---@field package library_version fun(): string
local Format = {}
Format.__index = Format

local COMPRESS = { level = true }
local DECOMPRESS = { max = true }

---The options of [`compress`] and [`compressor`].
---@class std.compress.compress_options
---@field level? integer the compression level: 0 to 9 (brotli 0 to 11, zstd 1 to 22) (default: 6, or 3 for zstd)

--- Compresses `data` (`opts.level`), as the format module's function does.
---@package
---@param data string
---@param opts? std.compress.compress_options
---@return string
function Format:compress(data, opts)
  check_data(data, "compress")
  local stream = new_stream(self, false, level_of(self.name, options(opts, COMPRESS, "compress"), "compress"))
  local out = assert(run(stream, data, "finish", "compress"))
  stream.core:close()
  return out
end

---The options of [`decompress`] and [`decompressor`].
---@class std.compress.decompress_options
---@field max? integer|false the most bytes it produces; `false` for no limit (default 64 MiB)

--- Decompresses `data`, at most `opts.max` bytes, as the format module's function does.
---@package
---@param data string
---@param opts? std.compress.decompress_options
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

--- A stream that compresses a piece at a time.
---@package
---@param opts? std.compress.compress_options
---@return std.compress.stream
function Format:compressor(opts)
  return new_stream(self, false, level_of(self.name, options(opts, COMPRESS, "compressor"), "compressor"))
end

--- A stream that decompresses a piece at a time, with the limit `opts.max`.
---@package
---@param opts? std.compress.decompress_options
---@return std.compress.stream
function Format:decompressor(opts)
  return new_stream(self, true, nil, max_of(options(opts, DECOMPRESS, "decompressor"), "decompressor"))
end

--- The version of the format's library, such as `1.3.2`.
---@package
---@return string
function Format:version()
  return self.library_version()
end

-- For the format modules only (std.compress.gzip and the others; not part of the
-- API): a format's table, its functions called with a dot (gzip.compress(data)).
-- `open(compressing, level)` makes a stream of the core's part; `version` gives
-- the library's version. The underscore keeps it out of the docs; a
-- `---@package` would forbid the format modules, which are other files.
---@return std.compress.format format the table of the format's functions
function compress._format(name, open, version)
  local t = { name = name, open = open, library_version = version }
  local api = {}
  for method, fn in pairs(Format) do
    if method ~= "__index" then api[method] = function(...) return fn(t, ...) end end
  end
  return api
end

--- Returns the format that `data` starts with, or `nil`.
---
--- The format is `"gzip"`, `"zlib"` or `"zstd"`, read from the first bytes of
--- the data. Brotli and raw deflate have no magic number, so they give `nil`.
---
--- # Examples
---
--- ```lua
--- local gzip = require("@std.compress.gzip")
--- local zlib = require("@std.compress.zlib")
--- compress.detect(gzip.compress("hello")) --> "gzip"
--- compress.detect(zlib.compress("hello")) --> "zlib"
--- compress.detect("hello") --> nil
--- ```
---@param data string the data to look at: only its first bytes count
---@return "gzip"|"zlib"|"zstd"|nil format the format, or `nil` when none matches
function compress.detect(data)
  check_data(data, "detect")
  local a, b, c, d = data:byte(1, 4)
  if a == 0x1f and b == 0x8b then return "gzip" end
  if a == 0x28 and b == 0xb5 and c == 0x2f and d == 0xfd then return "zstd" end
  if a and b and a % 16 == 8 and math.floor(a / 16) <= 7 and (a * 256 + b) % 31 == 0 then return "zlib" end
  return nil
end

return compress
