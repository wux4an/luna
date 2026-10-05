-- @std.math: arithmetic and statistics helpers (docs/specs/std-math.md),
-- with exact definitions: rounding modes, a compensated sum and NumPy's
-- default percentile method.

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

local MODES = {half_away = true, half_even = true, floor = true, ceil = true, trunc = true}

--- `x` rounded to `digits` decimals (default 0; negative rounds to tens,
--- hundreds…). `mode`: `"half_away"` (default, 2.5 → 3, -2.5 → -3),
--- `"half_even"` (2.5 → 2), `"floor"`, `"ceil"`, `"trunc"`. It rounds the
--- binary value, as Python does (1.005 is 1.00499…).
---
--- ```lua
--- math2.round(1.2345, 2)          --> 1.23
--- math2.round(2.5, 0, "half_even") --> 2
--- ```
---@param x number
---@param digits? integer
---@param mode? "half_away"|"half_even"|"floor"|"ceil"|"trunc"
---@return number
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

--- `x` limited to `[lo, hi]`.
---@param x number
---@param lo number
---@param hi number
---@return number
function M.clamp(x, lo, hi)
    check_number(x, 1, "clamp")
    if lo > hi then error("math.clamp: lo is greater than hi", 2) end
    if x < lo then return lo end
    if x > hi then return hi end
    return x
end

--- -1, 0 or 1 (NaN stays NaN).
---@param x number
---@return number
function M.sign(x)
    check_number(x, 1, "sign")
    if x > 0 then return 1 end
    if x < 0 then return -1 end
    return x -- 0, -0 or NaN
end

--- The value at `t` between `a` and `b` (`t` = 0 gives `a`, 1 gives `b`).
---@param a number
---@param b number
---@param t number
---@return number
function M.lerp(a, b, t)
    return a + (b - a) * t
end

--- Where `x` is between `a` and `b` (the inverse of `lerp`).
---@param a number
---@param b number
---@param x number
---@return number
function M.inverse_lerp(a, b, x)
    if a == b then error("math.inverse_lerp: a equals b", 2) end
    return (x - a) / (b - a)
end

--- `x` mapped from the range `[a1, b1]` to `[a2, b2]`.
---@return number
function M.remap(x, a1, b1, a2, b2)
    return M.lerp(a2, b2, M.inverse_lerp(a1, b1, x))
end

-- --- integers ------------------------------------------------------------------

local function check_integer(value, n, func)
    if type(value) ~= "number" or value ~= floor(value) or value == huge or value == -huge then
        error(("bad argument #%d to '%s' (integer expected)"):format(n, func), 3)
    end
end

--- The greatest common divisor (non-negative; `gcd(0, 0)` is 0).
---@param a integer
---@param b integer
---@param ... integer
---@return integer
function M.gcd(a, b, ...)
    local values = {a, b, ...}
    local g = 0
    for i, v in ipairs(values) do
        check_integer(v, i, "gcd")
        local x, y = abs(g), abs(v)
        while y ~= 0 do x, y = y, x % y end
        g = x
    end
    return g
end

--- The least common multiple (0 if any is 0).
---@param a integer
---@param b integer
---@param ... integer
---@return integer
function M.lcm(a, b, ...)
    local values = {a, b, ...}
    local l = 1
    for i, v in ipairs(values) do
        check_integer(v, i, "lcm")
        if v == 0 then return 0 end
        l = abs(l * v) / M.gcd(l, v)
    end
    return l
end

--- Whether `x` is a whole number (finite).
---@param x any
---@return boolean
function M.is_integer(x)
    return type(x) == "number" and x == floor(x) and x ~= huge and x ~= -huge
end

--- Whether `x` is NaN.
---@param x any
---@return boolean
function M.is_nan(x) return x ~= x end

--- Whether `x` is infinite.
---@param x any
---@return boolean
function M.is_inf(x) return x == huge or x == -huge end

--- Whether `x` is a finite number.
---@param x any
---@return boolean
function M.is_finite(x)
    return type(x) == "number" and x == x and x ~= huge and x ~= -huge
end

--- Whether `a` and `b` are equal within a relative tolerance (default
--- 1e-9) or an absolute one (default 0), as Python's `math.isclose`.
---@param a number
---@param b number
---@param rel? number
---@param abs_tol? number
---@return boolean
function M.approx_equal(a, b, rel, abs_tol)
    check_number(a, 1, "approx_equal")
    check_number(b, 2, "approx_equal")
    if a == b then return true end
    if a ~= a or b ~= b or M.is_inf(a) or M.is_inf(b) then return false end
    rel, abs_tol = rel or 1e-9, abs_tol or 0
    return abs(a - b) <= math.max(rel * math.max(abs(a), abs(b)), abs_tol)
end

-- --- statistics -----------------------------------------------------------------

--- The sum of a list, compensated (Kahan–Neumaier): small values added to
--- large ones are not lost. An empty list sums to 0.
---
--- ```lua
--- math2.sum({1e16, 1, -1e16})   --> 1   (a plain loop gives 0)
--- ```
---@param list number[]
---@return number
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

--- The arithmetic mean.
---@param list number[]
---@return number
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

--- The middle value (the mean of the two middle ones for an even count).
---@param list number[]
---@return number
function M.median(list)
    check_list(list, "median")
    local s = sorted(list)
    local n = #s
    if n % 2 == 1 then return s[(n + 1) / 2] end
    return (s[n / 2] + s[n / 2 + 1]) / 2
end

--- The most frequent value (the first one seen among ties).
---@param list any[]
---@return any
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

--- The variance: of the population, or of a sample (`sample = true`,
--- divided by n - 1).
---@param list number[]
---@param sample? boolean
---@return number
function M.variance(list, sample)
    check_list(list, "variance")
    local n = #list
    if sample and n < 2 then error("math.variance: a sample needs two values", 2) end
    local mean = M.mean(list)
    local squares = {}
    for i = 1, n do squares[i] = (list[i] - mean) ^ 2 end
    return M.sum(squares) / (sample and n - 1 or n)
end

--- The standard deviation (see `variance`).
---@param list number[]
---@param sample? boolean
---@return number
function M.stdev(list, sample)
    check_list(list, "stdev")
    return math.sqrt(M.variance(list, sample))
end

--- The `p`-th percentile (0–100), interpolating linearly between the
--- closest ranks: NumPy's default ("type 7" in R).
---
--- ```lua
--- math2.percentile({1, 2, 3, 4}, 25)   --> 1.75
--- ```
---@param list number[]
---@param p number
---@return number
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

--- The `n - 1` cut points that divide the values in `n` equal groups
--- (`n = 4`: quartiles), with `percentile`'s method.
---@param list number[]
---@param n integer
---@return number[]
function M.quantiles(list, n)
    check_list(list, "quantiles")
    if type(n) ~= "number" or n < 2 or n ~= floor(n) then error("math.quantiles: n must be an integer >= 2", 2) end
    local out = {}
    for k = 1, n - 1 do out[k] = M.percentile(list, 100 * k / n) end
    return out
end

--- The smallest value.
---@param list number[]
---@return number
function M.min(list)
    check_list(list, "min")
    local m = list[1]
    for i = 2, #list do
        if list[i] < m then m = list[i] end
    end
    return m
end

--- The largest value.
---@param list number[]
---@return number
function M.max(list)
    check_list(list, "max")
    local m = list[1]
    for i = 2, #list do
        if list[i] > m then m = list[i] end
    end
    return m
end

--- The smallest and the largest value.
---@param list number[]
---@return number min
---@return number max
function M.minmax(list)
    check_list(list, "minmax")
    return M.min(list), M.max(list)
end

return M
