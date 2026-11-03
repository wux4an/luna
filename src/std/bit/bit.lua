---@meta
-- Bitwise operations on 32-bit values, with the API of LuaJIT's `bit` module.
--
-- Lua 5.1 has no bitwise operators. The functions here give LuaJIT's results,
-- so code written for LuaJIT runs unchanged. Arguments are taken modulo 2^32,
-- and results are signed 32-bit numbers. For 64-bit values, use the methods of
-- [`@std.int64`]. A value that is not a number raises.
--
-- # Examples
--
-- ```lua
-- local bit = require("@std.bit")
-- local color = 0x12ab34
-- bit.band(bit.rshift(color, 16), 0xff) --> 0x12
-- bit.band(bit.rshift(color, 8), 0xff) --> 0xab
-- bit.band(color, 0xff) --> 0x34
-- bit.tohex(color, 6) --> "12ab34"
-- ```
--
-- # Topics
--
-- ## Converting
-- - [`tobit`]
-- - [`tohex`]
--
-- ## Logic
-- - [`bnot`]
-- - [`band`]
-- - [`bor`]
-- - [`bxor`]
--
-- ## Shifts and rotations
-- - [`lshift`]
-- - [`rshift`]
-- - [`arshift`]
-- - [`rol`]
-- - [`ror`]
--
-- ## Byte order
-- - [`bswap`]

-- Developer notes: the functions are native (native.c). The spec is
-- internals/specs/std-bit.md.

---@class std.bit
local bit = {}

--- Returns `x` as a signed 32-bit number.
---
--- `x` is rounded to the nearest integer, ties to even, then taken modulo 2^32.
---
--- # Examples
---
--- ```lua
--- bit.tobit(0xffffffff) --> -1
--- ```
---
--- With a value past the 32-bit range:
---
--- ```lua
--- bit.tobit(2 ^ 40 + 1234) --> 1234
--- ```
---@param x number the value to convert
---@return integer result the signed 32-bit number
function bit.tobit(x) end

--- Returns the low `n` hex digits of `x`, in upper case when `n` is negative.
---
--- `n` defaults to 8 and is capped at 8. A negative `n` means `-n` digits in
--- upper case.
---
--- # Examples
---
--- ```lua
--- bit.tohex(255, 4) --> "00ff"
--- bit.tohex(-1) --> "ffffffff"
--- ```
---
--- With upper case:
---
--- ```lua
--- bit.tohex(-1, -8) --> "FFFFFFFF"
--- ```
---@param x number the value; taken modulo 2^32
---@param n? integer digits to write: 8 when nil, at most 8; negative for upper case
---@return string hex the hex digits
function bit.tohex(x, n) end

--- Returns the bitwise NOT of `x`.
---
--- # Examples
---
--- ```lua
--- bit.bnot(0) --> -1
--- bit.bnot(0xff) --> -256
--- ```
---@param x number the value; taken modulo 2^32
---@return integer result the signed 32-bit result
function bit.bnot(x) end

--- Returns the bitwise AND of one or more values.
---
--- # Examples
---
--- ```lua
--- bit.band(0x12345678, 0xff) --> 0x78
--- ```
---
--- With more than two values:
---
--- ```lua
--- bit.band(0xff, 0x0f, 0x03) --> 3
--- ```
---@param x number the first value
---@param ... number more values to combine with `x`
---@return integer result the signed 32-bit result
function bit.band(x, ...) end

--- Returns the bitwise OR of one or more values.
---
--- # Examples
---
--- ```lua
--- bit.bor(1, 2, 4) --> 7
--- ```
---@param x number the first value
---@param ... number more values to combine with `x`
---@return integer result the signed 32-bit result
function bit.bor(x, ...) end

--- Returns the bitwise XOR of one or more values.
---
--- # Examples
---
--- ```lua
--- bit.bxor(5, 3) --> 6
--- ```
---@param x number the first value
---@param ... number more values to combine with `x`
---@return integer result the signed 32-bit result
function bit.bxor(x, ...) end

--- Returns `x` shifted left by `n` bits; zeros enter on the right.
---
--- `n` is taken modulo 32, so a shift by 32 changes nothing.
---
--- # Examples
---
--- ```lua
--- bit.lshift(1, 8) --> 256
--- ```
---
--- With a shift into the sign bit:
---
--- ```lua
--- bit.lshift(1, 31) --> -2147483648
--- ```
---@param x number the value; taken modulo 2^32
---@param n number the number of bits; taken modulo 32
---@return integer result the signed 32-bit result
function bit.lshift(x, n) end

--- Returns `x` shifted right by `n` bits; zeros enter on the left.
---
--- `n` is taken modulo 32, so a shift by 32 changes nothing.
---
--- # Examples
---
--- ```lua
--- bit.rshift(256, 8) --> 1
--- ```
---
--- Zeros enter on the left even for a negative `x`:
---
--- ```lua
--- bit.rshift(-256, 8) --> 16777215
--- ```
---@param x number the value; taken modulo 2^32
---@param n number the number of bits; taken modulo 32
---@return integer result the signed 32-bit result
function bit.rshift(x, n) end

--- Returns `x` shifted right by `n` bits; the sign bit enters on the left.
---
--- `n` is taken modulo 32.
---
--- # Examples
---
--- ```lua
--- bit.arshift(-256, 8) --> -1
--- ```
---
--- For a positive `x`, the result is the same as [`rshift`]:
---
--- ```lua
--- bit.arshift(256, 8) --> 1
--- ```
---@param x number the value; taken modulo 2^32
---@param n number the number of bits; taken modulo 32
---@return integer result the signed 32-bit result
function bit.arshift(x, n) end

--- Returns `x` rotated left by `n` bits; the bits that leave come back on the right.
---
--- `n` is taken modulo 32.
---
--- # Examples
---
--- ```lua
--- bit.tohex(bit.rol(0x12345678, 12)) --> "45678123"
--- ```
---@param x number the value; taken modulo 2^32
---@param n number the number of bits; taken modulo 32
---@return integer result the signed 32-bit result
function bit.rol(x, n) end

--- Returns `x` rotated right by `n` bits; the bits that leave come back on the left.
---
--- `n` is taken modulo 32.
---
--- # Examples
---
--- ```lua
--- bit.tohex(bit.ror(0x12345678, 12)) --> "67812345"
--- ```
---@param x number the value; taken modulo 2^32
---@param n number the number of bits; taken modulo 32
---@return integer result the signed 32-bit result
function bit.ror(x, n) end

--- Returns `x` with its four bytes in reverse order, which swaps the endianness.
---
--- # Examples
---
--- ```lua
--- bit.tohex(bit.bswap(0x12345678)) --> "78563412"
--- ```
---@param x number the value; taken modulo 2^32
---@return integer result the signed 32-bit result
function bit.bswap(x) end

return bit
