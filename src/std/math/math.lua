-- Arithmetic and statistics that Lua's `math` library lacks.
--
-- Every function has one exact definition, so a program does not have to guess which
-- rounding, sum or percentile it gets. [`round`] names its rounding mode, [`sum`]
-- compensates its rounding errors, and [`percentile`] uses the default method of NumPy.
-- A wrong argument type raises. A statistic of an empty list raises. A NaN in a list
-- propagates to the result.
--
-- The examples call the module `math2`, because `math` is Lua's own library.
--
-- # Examples
--
-- ```lua
-- local math2 = require("@std.math")
-- math2.round(2.5) --> 3
-- math2.round(1.2345, 2) --> 1.23
-- math2.clamp(15, 0, 10) --> 10
-- math2.percentile({1, 2, 3, 4}, 25) --> 1.75
-- ```
--
-- # Topics
--
-- ## Rounding and clamping
-- - [`round`]
-- - [`clamp`]
-- - [`sign`]
--
-- ## Interpolation
-- - [`lerp`]
-- - [`inverse_lerp`]
-- - [`remap`]
--
-- ## Integers
-- - [`gcd`]
-- - [`lcm`]
-- - [`is_integer`]
--
-- ## Checking numbers
-- - [`is_nan`]
-- - [`is_inf`]
-- - [`is_finite`]
-- - [`approx_equal`]
--
-- ## Sums and centers
-- - [`sum`]
-- - [`mean`]
-- - [`median`]
-- - [`mode`]
--
-- ## Spread and ranks
-- - [`variance`]
-- - [`stdev`]
-- - [`percentile`]
-- - [`quantiles`]
-- - [`min`]
-- - [`max`]
-- - [`minmax`]

-- Developer notes: pure Lua. The spec is internals/specs/std-math.md.

---@class std.math
local M = {}

local floor, abs, huge = math.floor, math.abs, math.huge

local function check_number(value, n, func)
  if type(value) ~= "number" then
    error(("bad argument #%d to '%s' (number expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local function check_list(list, func)
  if type(list) ~= "table" then
    error(("bad argument #1 to '%s' (table expected, got %s)"):format(func, type(list)), 3)
  end
  if #list == 0 then error(("math.%s: empty list"):format(func), 3) end
  for i = 1, #list do
    if type(list[i]) ~= "number" then
      error(("math.%s: item %d is not a number"):format(func, i), 3)
    end
  end
end

-- --- rounding ------------------------------------------------------------------

local function round_integer(y, mode)
  if mode == "floor" then return floor(y) end
  if mode == "ceil" then return -floor(-y) end
  if mode == "trunc" then return y < 0 and -floor(-y) or floor(y) end
  local f = floor(y)
  local diff = y - f -- exact for doubles: no y + 0.5 rounding error
  if diff < 0.5 then return f end
  if diff > 0.5 then return f + 1 end
  if mode == "half_even" then return f % 2 == 0 and f or f + 1 end
  return y < 0 and f or f + 1 -- half away from zero
end

local MODES = { half_away = true, half_even = true, floor = true, ceil = true, trunc = true }

--- Returns `x` rounded to `digits` decimals, or to tens, hundreds and so on when `digits`
--- is negative.
---
--- `mode` is `"half_away"` by default, which rounds 2.5 to 3 and -2.5 to -3. Other modes
--- are `"half_even"`, which rounds 2.5 to 2, and `"floor"`, `"ceil"` and `"trunc"`. The
--- binary value of `x` is rounded, as Python does: 1.005 is 1.00499... and rounds to 1.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.round(2.5) --> 3
--- math2.round(-2.5) --> -3
--- math2.round(1.2345, 2) --> 1.23
--- math2.round(2.5, 0, "half_even") --> 2
--- ```
---
--- # Raises
---
--- Raises if `x` is not a number, or if `mode` is not one of the modes above.
---@param x number the number to round
---@param digits? integer the number of decimals; 0 when nil
---@param mode? "half_away"|"half_even"|"floor"|"ceil"|"trunc" the rounding mode; `half_away` when nil
---@return number rounded the rounded number
function M.round(x, digits, mode)
  check_number(x, 1, "round")
  digits = digits or 0
  mode = mode or "half_away"
  if not MODES[mode] then error(("math.round: unknown mode %q"):format(tostring(mode)), 2) end
  if x ~= x or x == huge or x == -huge then return x end
  if digits == 0 then return round_integer(x, mode) end
  local scale = 10 ^ digits
  return round_integer(x * scale, mode) / scale
end

--- Returns `x` limited to the range from `lo` to `hi`.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.clamp(15, 0, 10) --> 10
--- math2.clamp(-3, 0, 10) --> 0
--- ```
---
--- # Raises
---
--- Raises if `x` is not a number, or if `lo` is greater than `hi`.
---@param x number the number to limit
---@param lo number the lowest value
---@param hi number the highest value
---@return number clamped `x`, or the limit it passes
function M.clamp(x, lo, hi)
  check_number(x, 1, "clamp")
  if lo > hi then error("math.clamp: lo is greater than hi", 2) end
  if x < lo then return lo end
  if x > hi then return hi end
  return x
end

--- Returns -1, 0 or 1 as `x` is negative, zero or positive.
---
--- A NaN stays NaN.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.sign(-4) --> -1
--- math2.sign(0) --> 0
--- math2.sign(0 / 0) ~= math2.sign(0 / 0) --> true
--- ```
---
--- # Raises
---
--- Raises if `x` is not a number.
---@param x number the number to check
---@return number sign -1, 0 or 1, or the NaN itself
function M.sign(x)
  check_number(x, 1, "sign")
  if x > 0 then return 1 end
  if x < 0 then return -1 end
  return x -- 0, -0 or NaN
end

-- --- interpolation -------------------------------------------------------------

--- Returns the value at `t` between `a` and `b`: `a` when `t` is 0, and `b` when `t` is 1.
---
--- `t` is not limited to the range from 0 to 1: it extrapolates beyond `a` and `b`.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.lerp(0, 10, 0.25) --> 2.5
--- ```
---@param a number the value at `t` = 0
---@param b number the value at `t` = 1
---@param t number the position between `a` and `b`
---@return number value the value at `t`
function M.lerp(a, b, t)
  return a + (b - a) * t
end

--- Returns where `x` is between `a` and `b`: 0 at `a`, 1 at `b`. It is the inverse of
--- [`lerp`].
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.inverse_lerp(0, 10, 2.5) --> 0.25
--- ```
---
--- # Raises
---
--- Raises if `a` equals `b`, because the position is then undefined.
---@param a number the value at position 0
---@param b number the value at position 1
---@param x number the value to locate
---@return number t the position of `x`
function M.inverse_lerp(a, b, x)
  if a == b then error("math.inverse_lerp: a equals b", 2) end
  return (x - a) / (b - a)
end

--- Returns `x`, mapped from the range from `a1` to `b1` onto the range from `a2` to `b2`.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.remap(5, 0, 10, 0, 100) --> 50
--- ```
---
--- # Raises
---
--- Raises if `a1` equals `b1`.
---@param x number the value to map
---@param a1 number the start of the source range
---@param b1 number the end of the source range
---@param a2 number the start of the target range
---@param b2 number the end of the target range
---@return number mapped the value in the target range
function M.remap(x, a1, b1, a2, b2)
  return M.lerp(a2, b2, M.inverse_lerp(a1, b1, x))
end

-- --- integers ------------------------------------------------------------------

local function check_integer(value, n, func)
  if type(value) ~= "number" or value ~= floor(value) or value == huge or value == -huge then
    error(("bad argument #%d to '%s' (integer expected)"):format(n, func), 3)
  end
end

--- Returns the greatest common divisor of the integers: never negative, and 0 for 0 and 0.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.gcd(12, 18) --> 6
--- math2.gcd(12, 18, 8) --> 2
--- math2.gcd(0, 0) --> 0
--- ```
---
--- # Raises
---
--- Raises if an argument is not an integer.
---@param a integer the first integer
---@param b integer the second integer
---@param ... integer more integers
---@return integer divisor the greatest common divisor
function M.gcd(a, b, ...)
  local values = { a, b, ... }
  local g = 0
  for i, v in ipairs(values) do
    check_integer(v, i, "gcd")
    local x, y = abs(g), abs(v)
    while y ~= 0 do x, y = y, x % y end
    g = x
  end
  return g
end

--- Returns the least common multiple of the integers: 0 when any of them is 0.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.lcm(4, 6) --> 12
--- math2.lcm(4, 0) --> 0
--- ```
---
--- # Raises
---
--- Raises if an argument is not an integer.
---@param a integer the first integer
---@param b integer the second integer
---@param ... integer more integers
---@return integer multiple the least common multiple
function M.lcm(a, b, ...)
  local values = { a, b, ... }
  local l = 1
  for i, v in ipairs(values) do
    check_integer(v, i, "lcm")
    if v == 0 then return 0 end
    l = abs(l * v) / M.gcd(l, v)
  end
  return l
end

--- Returns `true` if `x` is a whole number, and it is finite.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.is_integer(3.0) --> true
--- math2.is_integer(2.5) --> false
--- math2.is_integer("3") --> false
--- ```
---@param x any the value to check
---@return boolean whole whether `x` is a whole number
function M.is_integer(x)
  return type(x) == "number" and x == floor(x) and x ~= huge and x ~= -huge
end

--- Returns `true` if `x` is NaN, the result of an undefined number such as `0 / 0`.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.is_nan(0 / 0) --> true
--- math2.is_nan(1) --> false
--- ```
---@param x any the value to check
---@return boolean nan whether `x` is NaN
function M.is_nan(x) return x ~= x end

--- Returns `true` if `x` is infinite.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.is_inf(1 / 0) --> true
--- math2.is_inf(1) --> false
--- ```
---@param x any the value to check
---@return boolean infinite whether `x` is positive or negative infinity
function M.is_inf(x) return x == huge or x == -huge end

--- Returns `true` if `x` is a number other than NaN and the infinities.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.is_finite(1.5) --> true
--- math2.is_finite(1 / 0) --> false
--- ```
---@param x any the value to check
---@return boolean finite whether `x` is a finite number
function M.is_finite(x)
  return type(x) == "number" and x == x and x ~= huge and x ~= -huge
end

--- Returns `true` if `a` and `b` are equal within a tolerance.
---
--- The tolerance is relative (`rel`, 1e-9 by default) or absolute (`abs_tol`, 0 by default),
--- as Python's `math.isclose` checks it: whichever is larger applies.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.approx_equal(0.1 + 0.2, 0.3) --> true
--- math2.approx_equal(1, 1.1) --> false
--- math2.approx_equal(0, 1e-12, 0, 1e-9) --> true
--- ```
---
--- # Raises
---
--- Raises if `a` or `b` is not a number.
---@param a number the first number
---@param b number the second number
---@param rel? number the relative tolerance; 1e-9 when nil
---@param abs_tol? number the absolute tolerance; 0 when nil
---@return boolean close whether the numbers are close
function M.approx_equal(a, b, rel, abs_tol)
  check_number(a, 1, "approx_equal")
  check_number(b, 2, "approx_equal")
  if a == b then return true end
  if a ~= a or b ~= b or M.is_inf(a) or M.is_inf(b) then return false end
  rel, abs_tol = rel or 1e-9, abs_tol or 0
  return abs(a - b) <= math.max(rel * math.max(abs(a), abs(b)), abs_tol)
end

-- --- statistics -----------------------------------------------------------------

--- Returns the sum of a list, compensated (Kahan-Neumaier): small values added to large
--- ones are not lost. An empty list sums to 0.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.sum({1e16, 1, -1e16}) --> 1
--- ```
---
--- A plain loop gives 0 for the same list.
---
--- # Raises
---
--- Raises if `list` is not a table, or an item is not a number.
---@param list number[] the numbers to add
---@return number total the sum
function M.sum(list)
  if type(list) ~= "table" then error("bad argument #1 to 'sum' (table expected)", 2) end
  local s, c = 0, 0
  for i = 1, #list do
    local x = list[i]
    if type(x) ~= "number" then error(("math.sum: item %d is not a number"):format(i), 2) end
    local t = s + x
    if abs(s) >= abs(x) then
      c = c + ((s - t) + x)
    else
      c = c + ((x - t) + s)
    end
    s = t
  end
  return s + c
end

--- Returns the arithmetic mean of a list.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.mean({1, 2, 3, 4}) --> 2.5
--- ```
---
--- # Raises
---
--- Raises if the list is empty, or an item is not a number.
---@param list number[] the numbers
---@return number mean the arithmetic mean
function M.mean(list)
  check_list(list, "mean")
  return M.sum(list) / #list
end

local function sorted(list)
  local copy = {}
  for i = 1, #list do copy[i] = list[i] end
  table.sort(copy)
  return copy
end

--- Returns the middle value of a list: the mean of the two middle values when the count is
--- even.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.median({3, 1, 2}) --> 2
--- math2.median({1, 2, 3, 4}) --> 2.5
--- ```
---
--- # Raises
---
--- Raises if the list is empty, or an item is not a number.
---@param list number[] the numbers
---@return number median the middle value
function M.median(list)
  check_list(list, "median")
  local s = sorted(list)
  local n = #s
  if n % 2 == 1 then return s[(n + 1) / 2] end
  return (s[n / 2] + s[n / 2 + 1]) / 2
end

--- Returns the most frequent value of a list.
---
--- Among values with the same count, the one that reaches that count first is returned.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.mode({"a", "b", "b", "c"}) --> "b"
--- math2.mode({1, 2, 2, 1}) --> 2
--- ```
---
--- # Raises
---
--- Raises if the list is empty.
---@param list any[] the values
---@return any mode the most frequent value
function M.mode(list)
  if type(list) ~= "table" or #list == 0 then error("math.mode: empty list", 2) end
  local counts, best, best_count = {}, nil, 0
  for i = 1, #list do
    local v = list[i]
    counts[v] = (counts[v] or 0) + 1
    if counts[v] > best_count then best, best_count = v, counts[v] end
  end
  return best
end

--- Returns the variance of a list: of the population, or of a sample when `sample` is true.
---
--- A sample's variance divides by `n - 1` instead of `n`.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.variance({2, 4, 4, 4, 5, 5, 7, 9}) --> 4
--- math2.variance({2, 4, 4, 4, 5, 5, 7, 9}, true) > 4.5 --> true
--- ```
---
--- # Raises
---
--- Raises if the list is empty, an item is not a number, or `sample` is true for a list of
--- fewer than two values.
---@param list number[] the numbers
---@param sample? boolean whether the list is a sample; false when nil
---@return number variance the variance
function M.variance(list, sample)
  check_list(list, "variance")
  local n = #list
  if sample and n < 2 then error("math.variance: a sample needs two values", 2) end
  local mean = M.mean(list)
  local squares = {}
  for i = 1, n do squares[i] = (list[i] - mean) ^ 2 end
  return M.sum(squares) / (sample and n - 1 or n)
end

--- Returns the standard deviation of a list: the square root of its variance.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.stdev({2, 4, 4, 4, 5, 5, 7, 9}) --> 2
--- ```
---
--- # Raises
---
--- Raises as [`variance`] does.
---@param list number[] the numbers
---@param sample? boolean whether the list is a sample; false when nil
---@return number stdev the standard deviation
function M.stdev(list, sample)
  check_list(list, "stdev")
  return math.sqrt(M.variance(list, sample))
end

--- Returns the `p`-th percentile of a list, from 0 to 100.
---
--- It interpolates linearly between the two closest ranks. This is the default method of
--- NumPy, which R calls type 7.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.percentile({1, 2, 3, 4}, 25) --> 1.75
--- math2.percentile({1, 2, 3, 4}, 50) --> 2.5
--- ```
---
--- # Raises
---
--- Raises if the list is empty, an item is not a number, or `p` is not from 0 to 100.
---@param list number[] the numbers
---@param p number the percentile, from 0 to 100
---@return number value the value at the percentile
function M.percentile(list, p)
  check_list(list, "percentile")
  check_number(p, 2, "percentile")
  if p < 0 or p > 100 then error("math.percentile: p must be from 0 to 100", 2) end
  local s = sorted(list)
  local h = (#s - 1) * p / 100 + 1
  local lo = floor(h)
  if lo >= #s then return s[#s] end
  return s[lo] + (h - lo) * (s[lo + 1] - s[lo])
end

--- Returns the `n - 1` cut points that divide a list into `n` groups of equal count.
---
--- With `n` of 4, the cut points are the quartiles. They are computed as [`percentile`]
--- computes them.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.quantiles({1, 2, 3, 4}, 4) --> {1.75, 2.5, 3.25}
--- ```
---
--- # Raises
---
--- Raises if the list is empty, an item is not a number, or `n` is not an integer of 2 or more.
---@param list number[] the numbers
---@param n integer the number of groups, 2 or more
---@return number[] cuts the cut points, in order
function M.quantiles(list, n)
  check_list(list, "quantiles")
  if type(n) ~= "number" or n < 2 or n ~= floor(n) then error("math.quantiles: n must be an integer >= 2", 2) end
  local out = {}
  for k = 1, n - 1 do out[k] = M.percentile(list, 100 * k / n) end
  return out
end

--- Returns the smallest value of a list.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.min({3, 1, 2}) --> 1
--- ```
---
--- # Raises
---
--- Raises if the list is empty, or an item is not a number.
---@param list number[] the numbers
---@return number min the smallest value
function M.min(list)
  check_list(list, "min")
  local m = list[1]
  for i = 2, #list do
    if list[i] < m then m = list[i] end
  end
  return m
end

--- Returns the largest value of a list.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- math2.max({3, 1, 2}) --> 3
--- ```
---
--- # Raises
---
--- Raises if the list is empty, or an item is not a number.
---@param list number[] the numbers
---@return number max the largest value
function M.max(list)
  check_list(list, "max")
  local m = list[1]
  for i = 2, #list do
    if list[i] > m then m = list[i] end
  end
  return m
end

--- Returns the smallest and the largest value of a list.
---
--- # Examples
---
--- ```lua
--- # local math2 = require("@std.math")
--- local lo, hi = math2.minmax({3, 1, 2})
--- lo --> 1
--- hi --> 3
--- ```
---
--- # Raises
---
--- Raises if the list is empty, or an item is not a number.
---@param list number[] the numbers
---@return number min the smallest value
---@return number max the largest value
function M.minmax(list)
  check_list(list, "minmax")
  return M.min(list), M.max(list)
end

return M
