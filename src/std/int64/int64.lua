---@meta
-- @std.int64: exact 64-bit integers, signed and unsigned
-- (src/std/int64/native.c, internals/specs/std-int64.md). Lua 5.1 numbers are
-- doubles, exact only to 2^53; int64 values are exact over the whole range.
--
-- Values are interned: equal values of a kind are the same object, so `==`
-- and table keys work. Operators `+ - * / % ^` and unary `-` accept an int64
-- and a number (an integer within ±2^53); overflow wraps, `/` truncates
-- toward zero. Lua 5.1 cannot compare a userdata with a number: write
-- `x < int64(10)` or `x:lt(10)`, never `x < 10`. Mixing signed and
-- unsigned raises.

---@class std.int64.value
---@operator add(std.int64.value|number): std.int64.value
---@operator sub(std.int64.value|number): std.int64.value
---@operator mul(std.int64.value|number): std.int64.value
---@operator div(std.int64.value|number): std.int64.value
---@operator mod(std.int64.value|number): std.int64.value
---@operator pow(std.int64.value|number): std.int64.value
---@operator unm: std.int64.value
---@operator concat(string|number): string
local value = {}

--- `self < y`, exactly, also with any number.
---
--- ```lua
--- int64("9007199254740993"):lt(2 ^ 53)  --> false
--- ```
---@param y std.int64.value|number
---@return boolean
function value:lt(y) end

--- `self <= y`, exactly, also with any number.
---@param y std.int64.value|number
---@return boolean
function value:le(y) end

--- -1, 0 or 1 as `self` is less than, equal to or greater than `y`.
---
--- ```lua
--- int64(5):cmp(7)  --> -1
--- ```
---@param y std.int64.value|number
---@return integer
function value:cmp(y) end

--- Bitwise AND.
---
--- ```lua
--- int64.unsigned("0xff00"):band(0x0ff0):tohex(4)  --> "0f00"
--- ```
---@param y std.int64.value|number
---@return std.int64.value
function value:band(y) end

--- Bitwise OR.
---@param y std.int64.value|number
---@return std.int64.value
function value:bor(y) end

--- Bitwise XOR.
---@param y std.int64.value|number
---@return std.int64.value
function value:bxor(y) end

--- Bitwise NOT.
---@return std.int64.value
function value:bnot() end

--- Logical left shift; `n` modulo 64.
---
--- ```lua
--- int64(1):lshift(40)  --> 1099511627776
--- ```
---@param n integer
---@return std.int64.value
function value:lshift(n) end

--- Logical right shift; `n` modulo 64.
---@param n integer
---@return std.int64.value
function value:rshift(n) end

--- Arithmetic right shift (keeps the sign bit); `n` modulo 64.
---@param n integer
---@return std.int64.value
function value:arshift(n) end

--- Rotate left; `n` modulo 64.
---@param n integer
---@return std.int64.value
function value:rol(n) end

--- Rotate right; `n` modulo 64.
---@param n integer
---@return std.int64.value
function value:ror(n) end

--- Absolute value (`int64.min:abs()` wraps to `int64.min`).
---@return std.int64.value
function value:abs() end

--- Division treating both values as unsigned.
---
--- ```lua
--- int64(-1):udiv(2) == int64.max  --> true
--- ```
---@param y std.int64.value|number
---@return std.int64.value
function value:udiv(y) end

--- Remainder treating both values as unsigned.
---@param y std.int64.value|number
---@return std.int64.value
function value:umod(y) end

--- The value in `base` (2–36, default 10); same as `tostring(x)` by default.
---
--- ```lua
--- int64(255):tostring(2)  --> "11111111"
--- ```
---@param base? integer
---@return string
function value:tostring(base) end

--- The low `width` hex digits (default and at most 16), two's complement
--- for negative values; a negative width gives upper case.
---
--- ```lua
--- int64(-1):tohex()   --> "ffffffffffffffff"
--- int64(255):tohex(-4) --> "00FF"
--- ```
---@param width? integer
---@return string
function value:tohex(width) end

--- The value as a number, or `nil, message, "invalid"` when a number
--- cannot hold it exactly.
---
--- ```lua
--- int64(42):tonumber()  --> 42
--- ```
---@return number?
---@return string? message
---@return string? code
function value:tonumber() end

--- The 8 bytes of the value; `opts.endian` is `"little"` (default) or `"big"`.
---
--- ```lua
--- int64(1):tobytes({endian = "big"})  --> "\0\0\0\0\0\0\0\1"
--- ```
---@param opts? {endian?: "little"|"big"}
---@return string
function value:tobytes(opts) end

--- The same 64 bits as a signed value.
---@return std.int64.value
function value:signed() end

--- The same 64 bits as an unsigned value.
---
--- ```lua
--- int64(-1):unsigned() == int64.umax  --> true
--- ```
---@return std.int64.value
function value:unsigned() end

--- Whether the value is unsigned.
---@return boolean
function value:is_unsigned() end

---@class std.int64
---@overload fun(v: number|string|std.int64.value): std.int64.value?, string?, string?
local int64 = {}

--- The largest signed value, 2^63 - 1.
---@type std.int64.value
int64.max = nil
--- The smallest signed value, -2^63.
---@type std.int64.value
int64.min = nil
--- The largest unsigned value, 2^64 - 1.
---@type std.int64.value
int64.umax = nil
--- Signed zero.
---@type std.int64.value
int64.zero = nil

--- A signed value (same as `int64(v)`) from an integer number within
--- ±2^53, a string (decimal or `0x` hex, optional sign, `_` between digits)
--- or an int64 (by value). Returns `nil, message, "invalid"` when `v` is
--- not an integer or out of range.
---
--- ```lua
--- local id = int64("9_007_199_254_740_993")
--- print(id + 1)  --> 9007199254740994
--- ```
---@param v number|string|std.int64.value
---@return std.int64.value?
---@return string? message
---@return string? code
function int64.signed(v) end

--- An unsigned value; like `int64.signed`.
---
--- ```lua
--- int64.unsigned("0xcbf29ce484222325"):tohex()  --> "cbf29ce484222325"
--- ```
---@param v number|string|std.int64.value
---@return std.int64.value?
---@return string? message
---@return string? code
function int64.unsigned(v) end

--- Whether `v` is an int64 (either kind).
---@param v any
---@return boolean
function int64.is(v) end

--- A value from exactly 8 bytes, or `nil, message, "invalid"`.
--- `opts.endian` is `"little"` (default) or `"big"`; `opts.unsigned` gives
--- an unsigned value.
---
--- ```lua
--- int64.from_bytes("\1\0\0\0\0\0\0\0")  --> 1
--- ```
---@param s string
---@param opts? {endian?: "little"|"big", unsigned?: boolean}
---@return std.int64.value?
---@return string? message
---@return string? code
function int64.from_bytes(s, opts) end

return int64
