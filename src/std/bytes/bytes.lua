-- @std.bytes: binary data (internals/specs/std-bytes.md). Lua 5.3's
-- `string.pack` formats, a buffer to build data and a reader to parse it,
-- and the byte helpers strings lack. A mixed module: pack/unpack, the
-- buffer and xor are in the native core (src/std/bytes/native.c,
-- @std.bytes.native).
--
-- Integers of 7 bytes or more (`j`, `J`, `i8`, `I8`…) are `@std.int64`
-- values, signed or unsigned like their format; smaller ones are numbers.
require("@std.int64") -- the core returns int64 values: link it in binaries
local core = require("@std.bytes.native")

---@class std.bytes
local bytes = {}

--- Packs the values with a Lua 5.3 format: `<` `>` `=` endianness, `![n]`
--- alignment, `b`/`B`, `h`/`H`, `i[n]`/`I[n]` (1–16 bytes), `l`/`L`,
--- `j`/`J` (64-bit), `T`, `f`, `d`, `n`, `s[n]` (length-prefixed string),
--- `z` (zero-terminated), `x` (padding), `Xop` (align). Integers are numbers
--- (exact, within ±2^53) or int64. A value that does not fit raises.
---
--- ```lua
--- bytes.pack("<I4 s1", 0xcafebabe, "luna")  --> "\190\186\254\202\4luna"
--- ```
---@param fmt string
---@param ... any
---@return string
function bytes.pack(fmt, ...) return core.pack(fmt, ...) end

--- Unpacks values from `s` at `pos` (default 1; negative counts from the
--- end), then returns the position after them. Data that is too short
--- raises (use `bytes.reader` for data from outside).
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- # local r = bytes.reader(data)
--- local magic, name, next_pos = bytes.unpack("<I4 s1", data)
--- ```
---@param fmt string
---@param s string
---@param pos? integer
---@return any ...
function bytes.unpack(fmt, s, pos) return core.unpack(fmt, s, pos) end

--- The size of a format without variable-length options.
---
--- ```lua
--- bytes.packsize("<I4 I2")  --> 6
--- ```
---@param fmt string
---@return integer
function bytes.packsize(fmt) return core.packsize(fmt) end

-- The buffer is native: these stubs only carry its annotations.
---@diagnostic disable: missing-return
---@class std.bytes.buffer
---@operator len: integer
local buffer = {}

--- Appends strings, numbers (as text, like `io.write`) and int64 (decimal).
---@param ... string|number|std.int64.value
---@return std.bytes.buffer self
function buffer:write(...) end

--- Appends an unsigned integer of 8/16/32/64 bits (`write_u8`,
--- `write_u16`, `write_u32`, `write_u64`); signed: `write_i8`…`write_i64`.
--- `endian` is `"little"` (default) or `"big"`. A value out of range raises.
---
--- ```lua
--- bytes.buffer():write_u32(1, "big"):tostring()  --> "\0\0\0\1"
--- ```
---@param v integer|std.int64.value
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_u32(v, endian) end

---@param v integer|std.int64.value
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_u8(v, endian) end

---@param v integer|std.int64.value
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_u16(v, endian) end

---@param v integer|std.int64.value
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_u64(v, endian) end

---@param v integer|std.int64.value
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_i8(v, endian) end

---@param v integer|std.int64.value
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_i16(v, endian) end

---@param v integer|std.int64.value
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_i32(v, endian) end

---@param v integer|std.int64.value
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_i64(v, endian) end

--- Appends a 32-bit float (`write_f32`) or a 64-bit one (`write_f64`).
---@param v number
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_f32(v, endian) end

---@param v number
---@param endian? "little"|"big"
---@return std.bytes.buffer self
function buffer:write_f64(v, endian) end

--- Appends `bytes.pack(fmt, ...)`.
---@param fmt string
---@param ... any
---@return std.bytes.buffer self
function buffer:pack(fmt, ...) end

--- The size in bytes (also `#buf`).
---@return integer
function buffer:len() end

--- The contents.
---@return string
function buffer:tostring() end

--- Like `string.sub` on the contents.
---@param i integer
---@param j? integer
---@return string
function buffer:sub(i, j) end

--- Empties the buffer, keeping its memory.
---@return std.bytes.buffer self
function buffer:clear() end

---@diagnostic enable: missing-return

--- A growable byte buffer, optionally with `initial` contents.
---
--- ```lua
--- local buf = bytes.buffer()
--- buf:write_u32(1, "big"):write("payload"):write_u8(0)
--- local data = buf:tostring()
--- ```
---@param initial? string
---@return std.bytes.buffer
function bytes.buffer(initial) return core.buffer(initial) end

--- Reads an integer or float like the buffer writes it: `read_u8`…`read_u64`,
--- `read_i8`…`read_i64`, `read_f32`, `read_f64`, with `endian` `"little"`
--- (default) or `"big"`; 64-bit integers are int64. They return
--- `nil, message, "invalid"` when the data is short, and the position does
--- not move then.
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- # local r = bytes.reader(data)
--- local length = assert(r:read_u32("big"))
--- ```
---@class std.bytes.reader
---@field private s string
---@field private offset integer
---@field read_u8 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
---@field read_u16 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
---@field read_u32 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
---@field read_u64 fun(self: std.bytes.reader, endian?: "little"|"big"): std.int64.value?, string?, string?
---@field read_i8 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
---@field read_i16 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
---@field read_i32 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
---@field read_i64 fun(self: std.bytes.reader, endian?: "little"|"big"): std.int64.value?, string?, string?
---@field read_f32 fun(self: std.bytes.reader, endian?: "little"|"big"): number?, string?, string?
---@field read_f64 fun(self: std.bytes.reader, endian?: "little"|"big"): number?, string?, string?
local reader = {}
reader.__index = reader

local function pack_n(...)
  return { n = select("#", ...), ... }
end

local function check_endian(endian, n)
  if endian ~= nil and endian ~= "little" and endian ~= "big" then
    error(("bad argument #%d (endian must be \"little\" or \"big\")"):format(n), 3)
  end
  return endian == "big" and ">" or "<"
end

-- Reads one value with `fmt` (prefixed with the endianness) and moves on;
-- nil, message, "invalid" when the data is short or malformed.
local function read(self, func, fmt)
  local value, next_pos = core.try_unpack(fmt, self.s, self.offset + 1)
  if value == nil then
    return nil, ("reader.%s: %s"):format(func, next_pos), "invalid"
  end
  self.offset = next_pos - 1
  return value
end

--- `n` bytes, or `nil, message, "invalid"` when fewer are left.
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- # local r = bytes.reader(data)
--- local magic = assert(r:read(4))
--- ```
---@param n integer
---@return string? data
---@return string? message
---@return string? code
function reader:read(n)
  if type(n) ~= "number" or n < 0 or n ~= math.floor(n) then
    error("bad argument #1 to 'read' (non-negative integer expected)", 2)
  end
  if n > #self.s - self.offset then
    return nil, ("reader.read: %d bytes needed at byte %d, %d left"):format(n, self.offset + 1,
      #self.s - self.offset), "invalid"
  end
  local data = self.s:sub(self.offset + 1, self.offset + n)
  self.offset = self.offset + n
  return data
end

for _, spec in ipairs({ { "u8", "B" }, { "u16", "I2" }, { "u32", "I4" }, { "u64", "I8" }, { "i8", "b" }, { "i16", "i2" },
  { "i32", "i4" }, { "i64", "i8" }, { "f32", "f" }, { "f64", "d" } }) do
  local name, format = "read_" .. spec[1], spec[2]
  reader[name] = function(self, endian)
    return read(self, name, check_endian(endian, 1) .. format)
  end
end

--- Unpacks values with a format at the current position; `nil, message,
--- "invalid"` when the data is short or malformed. A bad format raises.
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- # local r = bytes.reader(data)
--- local id, name = r:unpack("<I4 s1")
--- ```
---@param fmt string
---@return any ...
function reader:unpack(fmt)
  -- try_unpack raises on a bad format and returns nil, message on bad data.
  local results = pack_n(core.try_unpack(fmt, self.s, self.offset + 1))
  if results[1] == nil then
    return nil, "reader.unpack: " .. results[2], "invalid"
  end
  self.offset = results[results.n] - 1
  return unpack(results, 1, results.n - 1)
end

--- The number of bytes read so far (an offset from the start, like
--- `file:seek`).
---@return integer
function reader:pos() return self.offset end

--- Moves to `offset` (0 to the size) and returns it.
---@param offset integer
---@return integer
function reader:seek(offset)
  if type(offset) ~= "number" or offset < 0 or offset > #self.s or offset ~= math.floor(offset) then
    error(("bad argument #1 to 'seek' (offset out of range 0..%d)"):format(#self.s), 2)
  end
  self.offset = offset
  return offset
end

--- The bytes left.
---@return integer
function reader:remaining() return #self.s - self.offset end

--- A reader over `s`. Reads return `nil, message, "invalid"` past the end
--- (data from outside is expected to be malformed sometimes).
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- # local r = bytes.reader(data)
--- local r = bytes.reader(data)
--- local version = assert(r:read_u8())
--- local name = assert(r:unpack("s1"))
--- ```
---@param s string
---@return std.bytes.reader
function bytes.reader(s)
  if type(s) ~= "string" then
    error(("bad argument #1 to 'reader' (string expected, got %s)"):format(type(s)), 2)
  end
  return setmetatable({ s = s, offset = 0 }, reader)
end

--- Bytewise XOR of two strings of the same length.
---
--- ```lua
--- bytes.xor("\1\2", "\3\3")  --> "\2\1"
--- ```
---@param a string
---@param b string
---@return string
function bytes.xor(a, b) return core.xor(a, b) end

--- Plain find (no patterns): the start and end of `sub` in `s` from `init`.
---
--- ```lua
--- bytes.find("a.b", ".")  --> 2, 2
--- ```
---@param s string
---@param sub string
---@param init? integer
---@return integer? start
---@return integer? finish
function bytes.find(s, sub, init) return string.find(s, sub, init, true) end

--- Splits `s` at every plain `sep`; an empty `sep` splits into bytes.
---
--- ```lua
--- bytes.split("a,b,,c", ",")  --> {"a", "b", "", "c"}
--- ```
---@param s string
---@param sep string
---@return string[]
function bytes.split(s, sep)
  local parts = {}
  if sep == "" then
    for i = 1, #s do parts[i] = s:sub(i, i) end
    return parts
  end
  local start = 1
  while true do
    local first, last = string.find(s, sep, start, true)
    if not first then break end
    parts[#parts + 1] = s:sub(start, first - 1)
    start = last + 1
  end
  parts[#parts + 1] = s:sub(start)
  return parts
end

--- Non-overlapping occurrences of `sub` (an empty `sub` counts `#s + 1`).
---
--- ```lua
--- bytes.count("aaaa", "aa")  --> 2
--- ```
---@param s string
---@param sub string
---@return integer
function bytes.count(s, sub)
  if sub == "" then return #s + 1 end
  local n, start = 0, 1
  while true do
    local _, last = string.find(s, sub, start, true)
    if not last then return n end
    n, start = n + 1, last + 1
  end
end

--- Whether `s` starts with `prefix`.
---
--- ```lua
--- bytes.starts_with("\137PNG...", "\137PNG")  --> true
--- ```
---@param s string
---@param prefix string
---@return boolean
function bytes.starts_with(s, prefix) return core.starts_with(s, prefix) end

--- Whether `s` ends with `suffix`.
---@param s string
---@param suffix string
---@return boolean
function bytes.ends_with(s, suffix) return core.ends_with(s, suffix) end

--- The bytes of `s` in reverse order.
---@param s string
---@return string
function bytes.reverse(s) return string.reverse(s) end

return bytes
