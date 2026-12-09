-- Reads and writes binary data in strings.
--
-- [`pack`] and [`unpack`] use the formats of Lua 5.3's `string.pack` and
-- `string.unpack`. Integers of 7 bytes or more are exact [`@std.int64`] values.
-- A buffer builds binary data, and a reader parses it. A reader returns an error
-- for data that is too short, because data from outside is often malformed. The
-- plain helpers, such as [`find`] and [`split`], take text as it is: they never
-- use patterns.
--
-- # Examples
--
-- ```lua
-- local bytes = require("@std.bytes")
-- local buf = bytes.buffer()
-- buf:write_u32(1, "big"):write("payload"):write_u8(0)
-- local data = buf:tostring()
-- data --> "\0\0\0\1payload\0"
-- local r = bytes.reader(data)
-- local version = assert(r:read_u32("big"))
-- version --> 1
-- ```
--
-- # Topics
--
-- ## Packing
-- - [`pack`]
-- - [`unpack`]
-- - [`packsize`]
--
-- ## Building
-- - [`buffer`]
--
-- ## Parsing
-- - [`reader`]
--
-- ## Plain helpers
-- - [`xor`]
-- - [`find`]
-- - [`split`]
-- - [`count`]
-- - [`starts_with`]
-- - [`ends_with`]
-- - [`reverse`]

-- Developer notes: a mixed module. pack, unpack, the buffer and xor are in its
-- native core (native.c, @std.bytes.native). The spec is
-- internals/specs/std-bytes.md.
require("@std.int64") -- the core returns int64 values: link it in binaries
local core = require("@std.bytes.native")

---@class std.bytes
local bytes = {}

--- Packs `...` into a string, in the format `fmt` of Lua 5.3.
---
--- Options: `<`, `>` and `=` set the endianness; `![n]` sets the alignment; `b`/`B`,
--- `h`/`H`, `i[n]`/`I[n]` (1 to 16 bytes), `l`/`L` and `j`/`J` (64 bits on every system), `T`, `f`,
--- `d` and `n` are the numbers; `s[n]` is a string with an `n`-byte length, `z` a
--- zero-terminated string, `x` a padding byte and `Xop` an alignment to `op`.
---
--- # Examples
---
--- ```lua
--- bytes.pack("<I4 s1", 0xcafebabe, "luna") --> "\190\186\254\202\4luna"
--- ```
---
--- With a big-endian 16-bit integer:
---
--- ```lua
--- bytes.pack(">I2", 258) --> "\1\2"
--- ```
---
--- # Notes
---
--- - A number given to an integer format must be an integer within ±2^53. Use an
---   [`@std.int64`] value for a larger one.
---
--- # Raises
---
--- Raises if a value does not fit its format, or if `fmt` is malformed.
---@param fmt string the format, as in Lua 5.3
---@param ... any the values, in the order of `fmt`
---@return string packed the packed bytes
function bytes.pack(fmt, ...) return core.pack(fmt, ...) end

--- Returns the values that `fmt` unpacks from `s`, then the position after them.
---
--- Unpacking starts at `pos`, and a negative `pos` counts from the end of `s`.
--- Data that is too short raises: use [`reader`] for data from outside.
---
--- # Examples
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- local version, name, next_pos = bytes.unpack("<I4 s1", data)
--- version --> 1
--- name --> "luna"
--- next_pos --> 10
--- ```
---
--- Starting at a position:
---
--- ```lua
--- local value, next_pos = bytes.unpack("<I2", "\1\0\2\0", 3)
--- value --> 2
--- next_pos --> 5
--- ```
---
--- # Raises
---
--- Raises if `s` is too short for `fmt`, or if `fmt` is malformed.
---@param fmt string the format, as in [`pack`]
---@param s string the packed bytes
---@param pos? integer where to start; 1 when nil
---@return any ... the values, then the position after them
function bytes.unpack(fmt, s, pos) return core.unpack(fmt, s, pos) end

--- Returns the size in bytes of a fixed-size format.
---
--- `s` and `z` have no fixed size, so a format with one of them raises.
---
--- # Examples
---
--- ```lua
--- bytes.packsize("<I4 I2") --> 6
--- ```
---
--- # Raises
---
--- Raises if `fmt` has a variable-length option (`s` or `z`), or if it is malformed.
---@param fmt string the format, as in [`pack`]
---@return integer size the size in bytes
function bytes.packsize(fmt) return core.packsize(fmt) end

-- The buffer is native: these stubs only carry its annotations.
---@diagnostic disable: missing-return

--- A growable byte buffer, made by [`buffer`]. Its write methods return the buffer.
---
--- # Examples
---
--- ```lua
--- local buf = bytes.buffer()
--- buf:write("id=", 7):write_u16(2, "big")
--- buf:tostring() --> "id=7\0\2"
--- ```
---@class std.bytes.buffer
---@operator len: integer
local buffer = {}

--- Appends each string, number or int64 value, and returns the buffer.
---
--- A number is written as text, like `io.write` writes it. An int64 value is written
--- as its decimal digits.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write("ab", 12):tostring() --> "ab12"
--- ```
---
--- # Raises
---
--- Raises if an argument is not a string, a number or an int64 value.
---@param ... string|number|std.int64.value what to append, in order
---@return std.bytes.buffer self the same buffer
function buffer:write(...) end

--- Appends `v` as an unsigned 32-bit integer, and returns the buffer.
---
--- `endian` is `"little"` (the default) or `"big"`. A value out of range raises.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write_u32(1, "big"):tostring() --> "\0\0\0\1"
--- ```
---@param v integer|std.int64.value the value, from 0 to 2^32 - 1
---@param endian? "little"|"big" the byte order; little when nil
---@return std.bytes.buffer self the same buffer
function buffer:write_u32(v, endian) end

--- Appends `v` as an unsigned 8-bit integer, and returns the buffer.
---
--- A value out of range raises. `endian` does not change one byte.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write_u8(255):tostring() --> "\255"
--- ```
---@param v integer|std.int64.value the value, from 0 to 255
---@param endian? "little"|"big" the byte order; it has no effect on one byte
---@return std.bytes.buffer self the same buffer
function buffer:write_u8(v, endian) end

--- Appends `v` as an unsigned 16-bit integer, and returns the buffer.
---
--- `endian` is `"little"` (the default) or `"big"`. A value out of range raises.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write_u16(258, "big"):tostring() --> "\1\2"
--- ```
---@param v integer|std.int64.value the value, from 0 to 2^16 - 1
---@param endian? "little"|"big" the byte order; little when nil
---@return std.bytes.buffer self the same buffer
function buffer:write_u16(v, endian) end

--- Appends `v` as an unsigned 64-bit integer, and returns the buffer.
---
--- A number must be an integer within ±2^53. Use an int64 value for a larger one.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write_u64(1, "big"):tostring() --> "\0\0\0\0\0\0\0\1"
--- ```
---@param v integer|std.int64.value the value, from 0 to 2^64 - 1
---@param endian? "little"|"big" the byte order; little when nil
---@return std.bytes.buffer self the same buffer
function buffer:write_u64(v, endian) end

--- Appends `v` as a signed 8-bit integer, and returns the buffer.
---
--- A value out of range raises. `endian` does not change one byte.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write_i8(-1):tostring() --> "\255"
--- ```
---@param v integer|std.int64.value the value, from -128 to 127
---@param endian? "little"|"big" the byte order; it has no effect on one byte
---@return std.bytes.buffer self the same buffer
function buffer:write_i8(v, endian) end

--- Appends `v` as a signed 16-bit integer, and returns the buffer.
---
--- `endian` is `"little"` (the default) or `"big"`. A value out of range raises.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write_i16(-2):tostring() --> "\254\255"
--- ```
---@param v integer|std.int64.value the value, from -2^15 to 2^15 - 1
---@param endian? "little"|"big" the byte order; little when nil
---@return std.bytes.buffer self the same buffer
function buffer:write_i16(v, endian) end

--- Appends `v` as a signed 32-bit integer, and returns the buffer.
---
--- `endian` is `"little"` (the default) or `"big"`. A value out of range raises.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write_i32(-3, "big"):tostring() --> "\255\255\255\253"
--- ```
---@param v integer|std.int64.value the value, from -2^31 to 2^31 - 1
---@param endian? "little"|"big" the byte order; little when nil
---@return std.bytes.buffer self the same buffer
function buffer:write_i32(v, endian) end

--- Appends `v` as a signed 64-bit integer, and returns the buffer.
---
--- A number must be an integer within ±2^53. Use an int64 value for a larger one.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write_i64(-1):tostring() --> "\255\255\255\255\255\255\255\255"
--- ```
---@param v integer|std.int64.value the value, from -2^63 to 2^63 - 1
---@param endian? "little"|"big" the byte order; little when nil
---@return std.bytes.buffer self the same buffer
function buffer:write_i64(v, endian) end

--- Appends `v` as a 32-bit float, and returns the buffer.
---
--- `v` is rounded to the nearest 32-bit float. `endian` is `"little"` (the default) or
--- `"big"`.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():write_f32(0.5, "big"):tostring() --> "\63\0\0\0"
--- ```
---@param v number the number to write
---@param endian? "little"|"big" the byte order; little when nil
---@return std.bytes.buffer self the same buffer
function buffer:write_f32(v, endian) end

--- Appends `v` as a 64-bit float, and returns the buffer.
---
--- `endian` is `"little"` (the default) or `"big"`.
---
--- # Examples
---
--- ```lua
--- local data = bytes.buffer():write_f64(-2.25, "big"):tostring()
--- local value = bytes.unpack(">d", data)
--- value --> -2.25
--- ```
---@param v number the number to write
---@param endian? "little"|"big" the byte order; little when nil
---@return std.bytes.buffer self the same buffer
function buffer:write_f64(v, endian) end

--- Appends the values packed with `fmt`, as [`pack`] does, and returns the buffer.
---
--- # Examples
---
--- ```lua
--- bytes.buffer():pack("<I2 s1", 2, "hi"):tostring() --> "\2\0\2hi"
--- ```
---@param fmt string the format, as in [`pack`]
---@param ... any the values, in the order of `fmt`
---@return std.bytes.buffer self the same buffer
function buffer:pack(fmt, ...) end

--- Returns the size of the buffer in bytes. `#buf` gives the same size.
---
--- # Examples
---
--- ```lua
--- local buf = bytes.buffer("hello")
--- buf:len() --> 5
--- #buf --> 5
--- ```
---@return integer size the size in bytes
function buffer:len() end

--- Returns the contents of the buffer as a string.
---
--- # Examples
---
--- ```lua
--- bytes.buffer("hi"):tostring() --> "hi"
--- ```
---@return string contents the bytes of the buffer
function buffer:tostring() end

--- Returns the bytes from `i` to `j` of the contents, like `string.sub` does.
---
--- A negative position counts from the end. `j` is the end of the contents when nil.
---
--- # Examples
---
--- ```lua
--- local buf = bytes.buffer("hello")
--- buf:sub(2, 3) --> "el"
--- buf:sub(-3) --> "llo"
--- ```
---@param i integer the first position
---@param j? integer the last position; the end of the contents when nil
---@return string bytes the bytes between the positions
function buffer:sub(i, j) end

--- Empties the buffer, keeping its memory, and returns the buffer.
---
--- # Examples
---
--- ```lua
--- local buf = bytes.buffer("hello")
--- buf:clear():len() --> 0
--- ```
---@return std.bytes.buffer self the same buffer
function buffer:clear() end

---@diagnostic enable: missing-return

--- Creates a growable byte buffer, filled with `initial` when it is given.
---
--- # Examples
---
--- ```lua
--- local buf = bytes.buffer()
--- buf:write_u32(1, "big"):write("payload"):write_u8(0)
--- local data = buf:tostring()
--- data --> "\0\0\0\1payload\0"
--- ```
---
--- With the contents of a string:
---
--- ```lua
--- bytes.buffer("hello"):len() --> 5
--- ```
---@param initial? string the first contents; empty when nil
---@return std.bytes.buffer buf the new buffer
function bytes.buffer(initial) return core.buffer(initial) end

--- A reader over a string: it parses binary data one value at a time.
---
--- Each read moves past the value it returns. A read that is too short returns
--- `nil, message, "invalid"` and does not move. `endian` is `"little"` (the default) or
--- `"big"` for the reads of more than one byte.
---
--- # Examples
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- local r = bytes.reader(data)
--- r:read_u32() --> 1
--- r:unpack("s1") --> "luna"
--- ```
---@class std.bytes.reader
---@field private s string
---@field private offset integer
--- Reads an unsigned 8-bit integer. `endian` has no effect on one byte.
---
--- # Examples
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- local r = bytes.reader(data)
--- r:read_u8() --> 1
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: no byte is left.
---@field read_u8 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
--- Reads an unsigned 16-bit integer, in the byte order `endian`: `"little"` by default, or `"big"`.
---
--- # Examples
---
--- ```lua
--- bytes.reader("\1\2"):read_u16("big") --> 258
--- bytes.reader("\1\2"):read_u16() --> 513
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: fewer than two bytes are left.
---@field read_u16 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
--- Reads an unsigned 32-bit integer, in the byte order `endian`: `"little"` by default, or `"big"`.
---
--- # Examples
---
--- ```lua
--- bytes.reader("\1\0\0\0\4luna"):read_u32() --> 1
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: fewer than four bytes are left.
---@field read_u32 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
--- Reads an unsigned 64-bit integer, as an int64 value, in the byte order `endian`.
---
--- # Examples
---
--- ```lua
--- tostring(bytes.reader(("\255"):rep(8)):read_u64()) --> "18446744073709551615"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: fewer than eight bytes are left.
---@field read_u64 fun(self: std.bytes.reader, endian?: "little"|"big"): std.int64.value?, string?, string?
--- Reads a signed 8-bit integer. `endian` has no effect on one byte.
---
--- # Examples
---
--- ```lua
--- bytes.reader("\255"):read_i8() --> -1
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: no byte is left.
---@field read_i8 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
--- Reads a signed 16-bit integer, in the byte order `endian`: `"little"` by default, or `"big"`.
---
--- # Examples
---
--- ```lua
--- bytes.reader("\254\255"):read_i16() --> -2
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: fewer than two bytes are left.
---@field read_i16 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
--- Reads a signed 32-bit integer, in the byte order `endian`: `"little"` by default, or `"big"`.
---
--- # Examples
---
--- ```lua
--- bytes.reader("\255\255\255\253"):read_i32("big") --> -3
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: fewer than four bytes are left.
---@field read_i32 fun(self: std.bytes.reader, endian?: "little"|"big"): integer?, string?, string?
--- Reads a signed 64-bit integer, as an int64 value, in the byte order `endian`.
---
--- # Examples
---
--- ```lua
--- tostring(bytes.reader(("\255"):rep(8)):read_i64()) --> "-1"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: fewer than eight bytes are left.
---@field read_i64 fun(self: std.bytes.reader, endian?: "little"|"big"): std.int64.value?, string?, string?
--- Reads a 32-bit float, in the byte order `endian`: `"little"` by default, or `"big"`.
---
--- # Examples
---
--- ```lua
--- bytes.reader(bytes.pack("<f", 0.5)):read_f32() --> 0.5
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: fewer than four bytes are left.
---@field read_f32 fun(self: std.bytes.reader, endian?: "little"|"big"): number?, string?, string?
--- Reads a 64-bit float, in the byte order `endian`: `"little"` by default, or `"big"`.
---
--- # Examples
---
--- ```lua
--- bytes.reader(bytes.pack(">d", -2.25)):read_f64("big") --> -2.25
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: fewer than eight bytes are left.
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

--- Returns the next `n` bytes, or `nil, message, "invalid"` when fewer are left.
---
--- The reader moves past the bytes it returns. A failed read does not move.
---
--- # Examples
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- local r = bytes.reader(data)
--- r:read(4) --> "\1\0\0\0"
--- r:read(4) --> "\4lun"
--- ```
---
--- With fewer bytes left than asked for:
---
--- ```lua
--- local r = bytes.reader("\1\2")
--- local data, message, code = r:read(4)
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: fewer than `n` bytes are left.
---
--- # Raises
---
--- Raises if `n` is not a non-negative integer.
---@param n integer the number of bytes; a non-negative integer
---@return string? data the bytes read
---@return string? message why it failed
---@return string? code `invalid` when fewer bytes are left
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

--- Returns the values that `fmt` unpacks at the current position, and moves past them.
---
--- Data that is too short or malformed returns `nil, message, "invalid"` and does not
--- move.
---
--- # Examples
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- local r = bytes.reader(data)
--- local version, name = r:unpack("<I4 s1")
--- version --> 1
--- name --> "luna"
--- ```
---
--- With data that is too short:
---
--- ```lua
--- local _, _, code = bytes.reader("\5ab"):unpack("s1")
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the data is too short or malformed for `fmt`.
---
--- # Raises
---
--- Raises if `fmt` is malformed.
---@param fmt string the format, as in [`pack`]
---@return any ... the values, without the position
function reader:unpack(fmt)
  -- try_unpack raises on a bad format and returns nil, message on bad data.
  local results = pack_n(core.try_unpack(fmt, self.s, self.offset + 1))
  if results[1] == nil then
    return nil, "reader.unpack: " .. results[2], "invalid"
  end
  self.offset = results[results.n] - 1
  return unpack(results, 1, results.n - 1)
end

--- Returns the number of bytes read so far, counted from 0 like `file:seek` does.
---
--- # Examples
---
--- ```lua
--- local r = bytes.reader("abc")
--- r:read(2)
--- r:pos() --> 2
--- ```
---@return integer pos the number of bytes read
function reader:pos() return self.offset end

--- Moves to `offset`, from 0 (the start) to the size of the data, and returns it.
---
--- # Examples
---
--- ```lua
--- local r = bytes.reader("abc")
--- r:seek(2) --> 2
--- r:read(1) --> "c"
--- ```
---
--- # Raises
---
--- Raises if `offset` is not an integer from 0 to the size of the data.
---@param offset integer the new position, from 0 to the size
---@return integer offset the new position
function reader:seek(offset)
  if type(offset) ~= "number" or offset < 0 or offset > #self.s or offset ~= math.floor(offset) then
    error(("bad argument #1 to 'seek' (offset out of range 0..%d)"):format(#self.s), 2)
  end
  self.offset = offset
  return offset
end

--- Returns the number of bytes left to read.
---
--- # Examples
---
--- ```lua
--- local r = bytes.reader("abc")
--- r:read(1)
--- r:remaining() --> 2
--- ```
---@return integer remaining the bytes left
function reader:remaining() return #self.s - self.offset end

--- Creates a reader over `s`, positioned at its start.
---
--- A read past the end returns `nil, message, "invalid"` instead of raising, because data
--- from outside is often malformed.
---
--- # Examples
---
--- ```lua
--- # local data = "\1\0\0\0\4luna"
--- local r = bytes.reader(data)
--- local version = assert(r:read_u32())
--- version --> 1
--- local name = assert(r:unpack("s1"))
--- name --> "luna"
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the data to read
---@return std.bytes.reader reader a new reader at the start of `s`
function bytes.reader(s)
  if type(s) ~= "string" then
    error(("bad argument #1 to 'reader' (string expected, got %s)"):format(type(s)), 2)
  end
  return setmetatable({ s = s, offset = 0 }, reader)
end

--- Returns the bytewise XOR of two strings of the same length.
---
--- # Examples
---
--- ```lua
--- bytes.xor("\1\2", "\3\3") --> "\2\1"
--- ```
---
--- # Raises
---
--- Raises if `a` and `b` differ in length.
---@param a string the first string
---@param b string the second string, as long as `a`
---@return string result the XOR of the bytes
function bytes.xor(a, b) return core.xor(a, b) end

--- Returns the start and end of the first plain occurrence of `sub` in `s`, from `init`.
---
--- Patterns are not used: `.` and `%` are ordinary bytes. Returns `nil` when `sub` is not
--- found.
---
--- # Examples
---
--- ```lua
--- local start, finish = bytes.find("a.b.c", ".", 3)
--- start --> 4
--- finish --> 4
--- ```
---
--- Not found:
---
--- ```lua
--- bytes.find("abc", "x") --> nil
--- ```
---@param s string the text to search
---@param sub string the bytes to find
---@param init? integer where to start searching; 1 when nil
---@return integer? start the position of the first byte found
---@return integer? finish the position of the last byte found
function bytes.find(s, sub, init) return string.find(s, sub, init, true) end

--- Splits `s` at every plain `sep`, and returns the parts as an array.
---
--- An empty `sep` splits `s` into its bytes.
---
--- # Examples
---
--- ```lua
--- bytes.split("a,b,,c", ",") --> {"a", "b", "", "c"}
--- ```
---@param s string the text to split
---@param sep string the separator, plain text
---@return string[] parts the parts, in order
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

--- Returns the number of non-overlapping occurrences of `sub` in `s`.
---
--- An empty `sub` counts `#s + 1`: one for each position between the bytes, as in Go.
---
--- # Examples
---
--- ```lua
--- bytes.count("aaaa", "aa") --> 2
--- ```
---@param s string the text to search
---@param sub string the bytes to count
---@return integer count the occurrences
function bytes.count(s, sub)
  if sub == "" then return #s + 1 end
  local n, start = 0, 1
  while true do
    local _, last = string.find(s, sub, start, true)
    if not last then return n end
    n, start = n + 1, last + 1
  end
end

--- Returns `true` if `s` starts with `prefix`.
---
--- # Examples
---
--- ```lua
--- bytes.starts_with("\137PNG\r\n", "\137PNG") --> true
--- ```
---@param s string the text to check
---@param prefix string the bytes it must start with
---@return boolean starts whether `s` starts with `prefix`
function bytes.starts_with(s, prefix) return core.starts_with(s, prefix) end

--- Returns `true` if `s` ends with `suffix`.
---
--- # Examples
---
--- ```lua
--- bytes.ends_with("archive.tar", ".tar") --> true
--- ```
---@param s string the text to check
---@param suffix string the bytes it must end with
---@return boolean ends whether `s` ends with `suffix`
function bytes.ends_with(s, suffix) return core.ends_with(s, suffix) end

--- Returns the bytes of `s` in reverse order.
---
--- # Examples
---
--- ```lua
--- bytes.reverse("\1\2\3") --> "\3\2\1"
--- ```
---@param s string the text to reverse
---@return string reversed the bytes in reverse order
function bytes.reverse(s) return string.reverse(s) end

return bytes
