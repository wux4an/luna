---@meta
-- @std.bit: bitwise operations on 32-bit values, LuaJIT's `bit` API
-- (src/std/bit/native.c, internals/specs/std-bit.md). Arguments are taken modulo
-- 2^32 (non-integers rounded to the nearest, ties to even); results are
-- signed 32-bit numbers. 64-bit operations are methods of `@std.int64`.

---@class std.bit
local bit = {}

--- `x` normalized to a signed 32-bit number.
---
--- ```lua
--- bit.tobit(0xffffffff)  --> -1
--- ```
---@param x number
---@return integer
function bit.tobit(x) end

--- `x` as `n` hex digits (default 8; at most 8); a negative `n` gives
--- upper case.
---
--- ```lua
--- bit.tohex(255, 4)   --> "00ff"
--- bit.tohex(-1, -8)   --> "FFFFFFFF"
--- ```
---@param x number
---@param n? integer
---@return string
function bit.tohex(x, n) end

--- Bitwise NOT.
---@param x number
---@return integer
function bit.bnot(x) end

--- Bitwise AND of one or more values.
---
--- ```lua
--- bit.band(0x12345678, 0xff)  --> 0x78
--- ```
---@param x number
---@param ... number
---@return integer
function bit.band(x, ...) end

--- Bitwise OR of one or more values.
---
--- ```lua
--- bit.bor(1, 2, 4)  --> 7
--- ```
---@param x number
---@param ... number
---@return integer
function bit.bor(x, ...) end

--- Bitwise XOR of one or more values.
---@param x number
---@param ... number
---@return integer
function bit.bxor(x, ...) end

--- Logical left shift; `n` is taken modulo 32.
---
--- ```lua
--- bit.lshift(1, 8)  --> 256
--- ```
---@param x number
---@param n number
---@return integer
function bit.lshift(x, n) end

--- Logical right shift (zeros enter on the left); `n` modulo 32.
---@param x number
---@param n number
---@return integer
function bit.rshift(x, n) end

--- Arithmetic right shift (the sign bit enters on the left); `n` modulo 32.
---@param x number
---@param n number
---@return integer
function bit.arshift(x, n) end

--- Rotate left; `n` modulo 32.
---@param x number
---@param n number
---@return integer
function bit.rol(x, n) end

--- Rotate right; `n` modulo 32.
---@param x number
---@param n number
---@return integer
function bit.ror(x, n) end

--- Swaps the bytes (endianness).
---
--- ```lua
--- bit.tohex(bit.bswap(0x12345678))  --> "78563412"
--- ```
---@param x number
---@return integer
function bit.bswap(x) end

return bit
