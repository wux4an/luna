---@meta
-- Exact 64-bit integers, signed and unsigned.
--
-- Lua 5.1 numbers are doubles, exact only up to 2^53. An int64 value is exact over
-- the whole 64-bit range, which suits IDs, file offsets, nanosecond timestamps and
-- 64-bit hashes. Call the module to make a signed value, or use [`unsigned`] for an
-- unsigned one. Values of each kind support `+ - * / % ^` and unary `-`, with
-- numbers too, and overflow wraps around. Equal values of a kind are the same
-- object, so `==` and table keys work.
--
-- Lua 5.1 never compares a userdata with a number: write `x < int64(10)` or
-- `x:lt(10)`, never `x < 10`. Signed and unsigned values cannot be mixed in one
-- operation: convert one with [`signed`] or [`unsigned`] first.
--
-- # Examples
--
-- ```lua
-- local int64 = require("@std.int64")
-- local id = int64("9007199254740993")
-- tostring(id + 1) --> "9007199254740994"
-- local hash = int64.unsigned("0xcbf29ce484222325")
-- hash:tohex() --> "cbf29ce484222325"
-- local seen = { [id] = true }
-- seen[int64("9007199254740993")] --> true
-- ```
--
-- # Topics
--
-- ## Making values
-- - [`signed`]
-- - [`unsigned`]
-- - [`from_bytes`]
--
-- ## Constants
-- - [`max`]
-- - [`min`]
-- - [`umax`]
-- - [`zero`]
--
-- ## Checking the kind
-- - [`is`]

-- Developer notes: the values are native (native.c). The spec is
-- internals/specs/std-int64.md, and the C API that other native modules use is
-- src/std/int64.h.

--- A 64-bit integer, signed or unsigned, made by [`int64`] or [`unsigned`].
---
--- `/` truncates toward zero and raises when dividing by zero. `%` has the sign of the
--- dividend. `^` takes a whole number that is not negative. The operators do not
--- accept a value of the other kind.
---
--- # Examples
---
--- ```lua
--- local big = int64("9007199254740993") * 2
--- tostring(big) --> "18014398509481986"
--- ```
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

--- Returns `true` if `self` is less than `y`, compared exactly.
---
--- Use this method instead of `<` with a number: Lua 5.1 does not compare a
--- value with a number through an operator. A NaN is never less than a value.
---
--- # Examples
---
--- ```lua
--- int64("9007199254740993"):lt(2 ^ 53) --> false
--- ```
---
--- With another int64 value:
---
--- ```lua
--- int64(5):lt(int64(7)) --> true
--- ```
---
--- # Raises
---
--- Raises if `y` is of the other kind (signed against unsigned), or is neither a
--- number nor an int64 value.
---@param y std.int64.value|number the value or number to compare with
---@return boolean less whether `self` is less than `y`
function value:lt(y) end

--- Returns `true` if `self` is less than or equal to `y`, compared exactly.
---
--- A NaN is never less than or equal to a value.
---
--- # Examples
---
--- ```lua
--- int64(10):le(10) --> true
--- int64(10):le(9.5) --> false
--- ```
---
--- # Raises
---
--- Raises if `y` is of the other kind (signed against unsigned), or is neither a
--- number nor an int64 value.
---@param y std.int64.value|number the value or number to compare with
---@return boolean less_equal whether `self` is less than or equal to `y`
function value:le(y) end

--- Returns -1, 0 or 1 as `self` is less than, equal to or greater than `y`.
---
--- # Examples
---
--- ```lua
--- int64(5):cmp(7) --> -1
--- int64(10):cmp(9.5) --> 1
--- ```
---
--- # Raises
---
--- Raises if `y` is NaN, because NaN has no order, or if `y` is of the other kind
--- (signed against unsigned), or is neither a number nor an int64 value.
---@param y std.int64.value|number the value or number to compare with
---@return integer order -1, 0 or 1
function value:cmp(y) end

--- Returns the bitwise AND of `self` and `y`.
---
--- # Examples
---
--- ```lua
--- int64.unsigned("0xff00"):band(0x0ff0):tohex(4) --> "0f00"
--- ```
---@param y std.int64.value|number the other operand
---@return std.int64.value result the AND of the bits
function value:band(y) end

--- Returns the bitwise OR of `self` and `y`.
---
--- # Examples
---
--- ```lua
--- int64(12):bor(3) == int64(15) --> true
--- ```
---@param y std.int64.value|number the other operand
---@return std.int64.value result the OR of the bits
function value:bor(y) end

--- Returns the bitwise XOR of `self` and `y`.
---
--- # Examples
---
--- ```lua
--- int64(12):bxor(10) == int64(6) --> true
--- ```
---@param y std.int64.value|number the other operand
---@return std.int64.value result the XOR of the bits
function value:bxor(y) end

--- Returns the bitwise NOT of `self`.
---
--- # Examples
---
--- ```lua
--- int64(0):bnot() == int64(-1) --> true
--- ```
---@return std.int64.value result the NOT of the bits
function value:bnot() end

--- Returns `self` shifted left by `n` bits; zeros enter on the right.
---
--- `n` is taken modulo 64, so a shift by 64 changes nothing.
---
--- # Examples
---
--- ```lua
--- int64(1):lshift(40) --> 1099511627776
--- ```
---@param n integer the number of bits, taken modulo 64
---@return std.int64.value result the shifted value
function value:lshift(n) end

--- Returns `self` shifted right by `n` bits; zeros enter on the left.
---
--- `n` is taken modulo 64.
---
--- # Examples
---
--- ```lua
--- int64(-1):rshift(60) == int64(15) --> true
--- ```
---@param n integer the number of bits, taken modulo 64
---@return std.int64.value result the shifted value
function value:rshift(n) end

--- Returns `self` shifted right by `n` bits; the sign bit enters on the left.
---
--- `n` is taken modulo 64.
---
--- # Examples
---
--- ```lua
--- int64(-16):arshift(2) == int64(-4) --> true
--- ```
---@param n integer the number of bits, taken modulo 64
---@return std.int64.value result the shifted value
function value:arshift(n) end

--- Returns `self` rotated left by `n` bits.
---
--- `n` is taken modulo 64.
---
--- # Examples
---
--- ```lua
--- int64.unsigned("0x0123456789abcdef"):rol(4):tohex() --> "123456789abcdef0"
--- ```
---@param n integer the number of bits, taken modulo 64
---@return std.int64.value result the rotated value
function value:rol(n) end

--- Returns `self` rotated right by `n` bits.
---
--- `n` is taken modulo 64.
---
--- # Examples
---
--- ```lua
--- int64.unsigned("0x0123456789abcdef"):ror(4):tohex() --> "f0123456789abcde"
--- ```
---@param n integer the number of bits, taken modulo 64
---@return std.int64.value result the rotated value
function value:ror(n) end

--- Returns the absolute value of `self`.
---
--- The value wraps as `-int64.min` does: `int64.min:abs()` is `int64.min`.
---
--- # Examples
---
--- ```lua
--- int64(-5):abs() == int64(5) --> true
--- int64.min:abs() == int64.min --> true
--- ```
---@return std.int64.value result the absolute value
function value:abs() end

--- Returns `self` divided by `y`, both taken as unsigned values.
---
--- # Examples
---
--- ```lua
--- int64(-1):udiv(2) == int64.max --> true
--- ```
---
--- # Raises
---
--- Raises if `y` is zero.
---@param y std.int64.value|number the divisor
---@return std.int64.value quotient the unsigned quotient
function value:udiv(y) end

--- Returns the remainder of `self` divided by `y`, both taken as unsigned values.
---
--- # Examples
---
--- ```lua
--- int64(-1):umod(10) == int64(5) --> true
--- ```
---
--- # Raises
---
--- Raises if `y` is zero.
---@param y std.int64.value|number the divisor
---@return std.int64.value remainder the unsigned remainder
function value:umod(y) end

--- Returns `self` as text, in decimal or in `base`.
---
--- # Examples
---
--- ```lua
--- int64(255):tostring() --> "255"
--- int64(255):tostring(2) --> "11111111"
--- ```
---
--- # Raises
---
--- Raises if `base` is not from 2 to 36.
---@param base? integer the base, from 2 to 36; 10 when nil
---@return string text the digits, with a `-` for a negative value
function value:tostring(base) end

--- Returns the low `width` hex digits of `self`, in upper case when `width` is negative.
---
--- `width` is 16 when nil, and it is capped at 16. A negative value is written in two's
--- complement, the 64 bits as they are.
---
--- # Examples
---
--- ```lua
--- int64(-1):tohex() --> "ffffffffffffffff"
--- int64(255):tohex(-4) --> "00FF"
--- ```
---@param width? integer the number of digits; 16 when nil, upper case when negative
---@return string hex the hex digits
function value:tohex(width) end

--- Returns `self` as a number, or `nil, message, "invalid"` if it is not exact.
---
--- A number cannot hold a value exactly when the value needs more bits than a double
--- keeps, as 2^53 + 1 does. Powers of two are always exact.
---
--- # Examples
---
--- ```lua
--- int64(42):tonumber() --> 42
--- ```
---
--- With a value that a number cannot hold:
---
--- ```lua
--- local value, message, code = int64("9007199254740993"):tonumber()
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: a number cannot hold the value exactly.
---@return number? number the value as a number
---@return string? message why it failed
---@return string? code `invalid` when a number cannot hold the value exactly
function value:tonumber() end

--- The options of [`tobytes`].
---@class std.int64.tobytes_options
---@field endian? "little"|"big" the byte order; default `"little"`

--- Returns the 8 bytes of `self`, in the order that `opts.endian` gives.
---
--- # Examples
---
--- ```lua
--- int64(1):tobytes() --> "\1\0\0\0\0\0\0\0"
--- int64(1):tobytes({ endian = "big" }) --> "\0\0\0\0\0\0\0\1"
--- ```
---
--- # Raises
---
--- Raises if `opts.endian` is neither `"little"` nor `"big"`.
---@param opts? std.int64.tobytes_options
---@return string bytes the 8 bytes
function value:tobytes(opts) end

--- Returns the same 64 bits as a signed value.
---
--- Only the kind changes: the bits stay as they are.
---
--- # Examples
---
--- ```lua
--- int64.unsigned("0xffffffffffffffff"):signed() == int64(-1) --> true
--- ```
---@return std.int64.value signed the same bits, signed
function value:signed() end

--- Returns the same 64 bits as an unsigned value.
---
--- Only the kind changes: the bits stay as they are.
---
--- # Examples
---
--- ```lua
--- int64(-1):unsigned() == int64.umax --> true
--- ```
---@return std.int64.value unsigned the same bits, unsigned
function value:unsigned() end

--- Returns `true` if the value is unsigned.
---
--- # Examples
---
--- ```lua
--- int64.unsigned(1):is_unsigned() --> true
--- int64(1):is_unsigned() --> false
--- ```
---@return boolean unsigned whether the value is unsigned
function value:is_unsigned() end

---@class std.int64
---@overload fun(v: number|string|std.int64.value): std.int64.value?, string?, string?
local int64 = {}

--- The largest signed value, 2^63 - 1.
---
--- # Examples
---
--- ```lua
--- tostring(int64.max) --> "9223372036854775807"
--- ```
---@type std.int64.value
int64.max = nil
--- The smallest signed value, -2^63.
---
--- # Examples
---
--- ```lua
--- tostring(int64.min) --> "-9223372036854775808"
--- ```
---@type std.int64.value
int64.min = nil
--- The largest unsigned value, 2^64 - 1.
---
--- # Examples
---
--- ```lua
--- tostring(int64.umax) --> "18446744073709551615"
--- ```
---@type std.int64.value
int64.umax = nil
--- The signed zero value.
---
--- # Examples
---
--- ```lua
--- tostring(int64.zero) --> "0"
--- ```
---@type std.int64.value
int64.zero = nil

--- Creates a signed value from `v`; the same as calling `int64(v)`.
---
--- `v` is an integer number within ±2^53, a string, or an int64 value. A string is
--- decimal, or `0x` hexadecimal, with an optional sign and `_` between digits.
---
--- # Examples
---
--- ```lua
--- local id = int64("9_007_199_254_740_993")
--- tostring(id + 1) --> "9007199254740994"
--- ```
---
--- From a hexadecimal string:
---
--- ```lua
--- tostring(int64("0x7fffffffffffffff")) --> "9223372036854775807"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `v` is not an integer, or it is out of the signed range.
---
--- # Raises
---
--- Raises if `v` is not a number, a string or an int64 value.
---@param v number|string|std.int64.value the number, string or int64 value to convert
---@return std.int64.value? value the signed value
---@return string? message why it failed
---@return string? code `invalid` when `v` is out of range
function int64.signed(v) end

--- Creates an unsigned value from `v`, like [`signed`] does.
---
--- A negative number, string or int64 value is `invalid`: an unsigned value has no sign.
---
--- # Examples
---
--- ```lua
--- tostring(int64.unsigned("0xcbf29ce484222325")) --> "14695981039346656037"
--- ```
---
--- With a negative number:
---
--- ```lua
--- local value, message, code = int64.unsigned(-1)
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `v` is not an integer, or it is out of the unsigned range.
---
--- # Raises
---
--- Raises if `v` is not a number, a string or an int64 value.
---@param v number|string|std.int64.value the number, string or int64 value to convert
---@return std.int64.value? value the unsigned value
---@return string? message why it failed
---@return string? code `invalid` when `v` is out of range
function int64.unsigned(v) end

--- Returns `true` if `v` is an int64 value, signed or unsigned.
---
--- # Examples
---
--- ```lua
--- int64.is(int64(1)) --> true
--- int64.is(1) --> false
--- ```
---@param v any the value to check
---@return boolean is_int64 whether `v` is an int64 value
function int64.is(v) end

--- The options of [`from_bytes`].
---@class std.int64.from_bytes_options
---@field endian? "little"|"big" the byte order; default `"little"`
---@field unsigned? boolean whether the value is unsigned; default `false`

--- Creates a value from the 8 bytes of `s`, or returns `nil, message, code`.
---
--- `opts.endian` is `"little"` (the default) or `"big"`. `opts.unsigned` makes an
--- unsigned value; by default the value is signed.
---
--- # Examples
---
--- ```lua
--- int64.from_bytes("\1\0\0\0\0\0\0\0") --> 1
--- int64.from_bytes("\0\0\0\0\0\0\0\1", { endian = "big" }) --> 1
--- int64.from_bytes(("\255"):rep(8), { unsigned = true }) == int64.umax --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `s` is not exactly 8 bytes long.
---@param s string the 8 bytes
---@param opts? std.int64.from_bytes_options
---@return std.int64.value? value the value made from the bytes
---@return string? message why it failed
---@return string? code `invalid` when `s` is not 8 bytes long
function int64.from_bytes(s, opts) end

return int64
