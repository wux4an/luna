-- @std.math (internals/specs/std-math.md). Expected statistics are NumPy's and
-- Python's statistics module's documented results.
local math2 = require("@std.math")
local test = require("@std.test")

local function close(a, b) return math.abs(a - b) < 1e-12 end

test("round: modes, digits, the .5 boundaries", function()
  test.eq({ math2.round(2.5), math2.round(-2.5), math2.round(2.4999), math2.round(0.49999999999999994) }, { 3, -3, 2, 0 })
  test.eq({ math2.round(2.5, 0, "half_even"), math2.round(3.5, 0, "half_even"), math2.round(-2.5, 0, "half_even") },
    { 2, 4, -2 })
  test.eq({ math2.round(1.7, 0, "floor"), math2.round(-1.2, 0, "ceil"), math2.round(-1.7, 0, "trunc") }, { 1, -1, -1 })
  test.eq({ math2.round(1.2345, 2), math2.round(1234, -2), math2.round(-0.125, 2) }, { 1.23, 1200, -0.13 })
  local nan = math2.round(0 / 0)
  test.ok(nan ~= nan)
  test.eq(math2.round(math.huge), math.huge)
  test.raises(function() math2.round(1, 0, "up") end, "unknown mode")
end)

test("clamp, sign, lerp", function()
  test.eq({ math2.clamp(15, 0, 10), math2.clamp(-1, 0, 10), math2.clamp(5, 0, 10) }, { 10, 0, 5 })
  test.raises(function() math2.clamp(1, 2, 1) end, "lo is greater")
  test.eq({ math2.sign(-3), math2.sign(0), math2.sign(9) }, { -1, 0, 1 })
  test.eq({ math2.lerp(0, 10, 0.25), math2.inverse_lerp(0, 10, 2.5), math2.remap(5, 0, 10, 100, 200) },
    { 2.5, 0.25, 150 })
end)

test("gcd, lcm, predicates, approx_equal", function()
  test.eq({ math2.gcd(12, 18), math2.gcd(-12, 18), math2.gcd(0, 5), math2.gcd(0, 0), math2.gcd(12, 18, 8) },
    { 6, 6, 5, 0, 2 })
  test.eq({ math2.lcm(4, 6), math2.lcm(4, 6, 10), math2.lcm(0, 3), math2.lcm(-4, 6) }, { 12, 60, 0, 12 })
  test.raises(function() math2.gcd(1.5, 2) end, "integer expected")
  test.eq({ math2.is_integer(3), math2.is_integer(3.5), math2.is_integer(math.huge), math2.is_integer("3") },
    { true, false, false, false })
  test.eq({ math2.is_nan(0 / 0), math2.is_inf(-math.huge), math2.is_finite(1), math2.is_finite(0 / 0) },
    { true, true, true, false })
  test.ok(math2.approx_equal(0.1 + 0.2, 0.3) and not math2.approx_equal(1, 1.001))
  test.ok(math2.approx_equal(1e-12, 0, 1e-9, 1e-9) and not math2.approx_equal(1e-12, 0))
end)

test("sum is compensated", function()
  test.eq(math2.sum({ 1e16, 1, -1e16 }), 1)
  local tenths = {}
  for i = 1, 10 do tenths[i] = 0.1 end
  test.eq(math2.sum(tenths), 1)
  test.eq(math2.sum({}), 0)
end)

test("mean, median, mode, variance, stdev", function()
  test.eq({ math2.mean({ 1, 2, 3, 4 }), math2.median({ 3, 1, 2 }), math2.median({ 4, 1, 3, 2 }) }, { 2.5, 2, 2.5 })
  test.eq({ math2.mode({ 1, 2, 2, 3, 3 }), math2.mode({ "a", "b", "a" }) }, { 2, "a" })
  local data = { 2, 4, 4, 4, 5, 5, 7, 9 }
  test.eq({ math2.variance(data), math2.stdev(data) }, { 4, 2 })
  test.ok(close(math2.stdev(data, true), 2.138089935299395))
  -- Python's statistics docs: variance([2.75, 1.75, 1.25, 0.25, 0.5, 1.25, 3.5]) = 1.3720238095238095
  test.ok(close(math2.variance({ 2.75, 1.75, 1.25, 0.25, 0.5, 1.25, 3.5 }, true), 1.3720238095238095))
  test.raises(function() math2.mean({}) end, "empty list")
  test.raises(function() math2.variance({ 1 }, true) end, "two values")
  test.raises(function() math2.mean({ 1, "x" }) end, "item 2 is not a number")
end)

test("percentile and quantiles: NumPy's default method", function()
  test.eq({ math2.percentile({ 1, 2, 3, 4 }, 25), math2.percentile({ 1, 2, 3, 4 }, 50) }, { 1.75, 2.5 })
  test.ok(close(math2.percentile({ 1, 2, 3, 4 }, 90), 3.7))
  test.ok(close(math2.percentile({ 15, 20, 35, 40, 50 }, 40), 29))
  test.eq({ math2.percentile({ 7 }, 99), math2.percentile({ 5, 1 }, 0), math2.percentile({ 5, 1 }, 100) }, { 7, 1, 5 })
  test.eq(math2.quantiles({ 1, 2, 3, 4, 5 }, 4), { 2, 3, 4 })
  test.raises(function() math2.percentile({ 1 }, 101) end, "from 0 to 100")
end)

test("min, max, minmax and the alias", function()
  test.eq({ math2.min({ 3, 1, 2 }), math2.max({ 3, 1, 2 }) }, { 1, 3 })
  test.eq({ math2.minmax({ 3, -1, 2 }) }, { -1, 3 })
  test.ok(require("std.math") == math2)
  test.ok(math.floor ~= nil and math2.floor == nil, "Lua's math is untouched")
end)
