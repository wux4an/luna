-- @std.bench (internals/specs/std-bench.md): statistics on a fake clock, where
-- each operation of a benchmark takes an exact, known time.
local bench = require("@std.bench")
local test = require("@std.test")

-- A clock that only moves when the benchmark's operations run: each call
-- of op() takes `cost` seconds (a list of costs is used in turn, sample
-- after sample, to make samples differ).
local function fake(cost)
  local now = 0
  local clock = function() return now end
  local op = function() now = now + cost end
  return clock, op
end

test("statistics: exact mean, deviation, rate and iterations", function()
  local clock, op = fake(1e-6)
  local r = bench.run(op, { clock = clock, time = 0.05, warmup = 0.01 })
  -- ~10 ms per sample: 10 000 iterations of 1 µs; 0.05 s: 5 samples.
  test.eq({ r.iterations, r.samples }, { 10000, 5 })
  assert(r.rsd < 1e-9, r.rsd)
  assert(math.abs(r.mean - 1e-6) < 1e-15, r.mean)
  assert(math.abs(r.ops - 1e6) < 1e-3, r.ops)
end)

test("loop: fn(n) runs the iterations itself", function()
  local now, calls = 0, {}
  local r = bench.run(function(n)
    calls[#calls + 1] = n
    now = now + n * 2e-6
  end, { clock = function() return now end, time = 0.05, warmup = 0.01, loop = true })
  test.eq(r.iterations, 5000)
  test.eq(calls[#calls], 5000)
  assert(math.abs(r.mean - 2e-6) < 1e-15, r.mean)
end)

test("the deviation of samples that differ", function()
  -- Samples alternate between 1 and 3 µs per operation.
  local now, calls = 0, 0
  local r = bench.run(function(n)
    calls = calls + 1
    now = now + n * (calls % 2 == 0 and 1e-6 or 3e-6)
  end, { clock = function() return now end, time = 0.01, warmup = 0, loop = true, min_iterations = 100 })
  assert(r.rsd > 20, r.rsd)
end)

test("min_iterations", function()
  local clock, op = fake(1)
  test.eq(bench.run(op, { clock = clock, time = 0, warmup = 0, min_iterations = 3 }).iterations, 3)
end)

test("a group's lines: aligned, the fastest marked, the others compared", function()
  local lines = {}
  bench._configure({ out = { write = function(_, ...) lines[#lines + 1] = table.concat({ ... }) end, flush = function() end } })
  local now = 0
  local opts = { clock = function() return now end, time = 0.05, warmup = 0.01 }
  bench("alone", function() now = now + 41.2e-6 end, opts)
  bench.group("encode", function()
    bench("compact", function() now = now + 12.9e-6 end)
    bench("pretty", function() now = now + 15.1e-6 end)
  end, opts)
  bench._configure({})
  test.eq(table.concat(lines), table.concat({
    "  alone              41.2 µs/op  ±0.0%  24 272 ops/s\n",
    "  encode\n",
    "    compact          12.9 µs/op  ±0.0%  77 519 ops/s   fastest\n",
    "    pretty           15.1 µs/op  ±0.0%  66 225 ops/s   1.17× slower\n",
  }))
end)

test("units and thousands", function()
  test.eq({ bench._duration(1.5), bench._duration(0.0123), bench._duration(4.2e-7), bench._duration(2e-10) },
    { "1.50 s", "12.3 ms", "420 ns", "0.20 ns" })
  test.eq({ bench._thousands(1234567), bench._thousands(12), bench._thousands(1000) }, { "1 234 567", "12", "1 000" })
end)

test("bad arguments raise", function()
  test.raises(function() bench.run(1) end, "function expected")
  test.raises(function() bench.run(function() end, { speed = 1 }) end, "unknown option 'speed'")
  test.raises(function() bench.group("a", function() bench.group("b", function() end) end) end, "cannot be nested")
end)

test("fn gets no arguments, and n only with loop", function()
  local counts = {}
  local now = 0
  local clock = function()
    now = now + 1e-6
    return now
  end
  bench.run(function(...) counts[#counts + 1] = select("#", ...) end, { clock = clock, time = 0.001, warmup = 0 })
  test.eq(counts[1], 0)
  for _, n in ipairs(counts) do test.eq(n, 0) end
  local given = {}
  bench.run(function(...) given[#given + 1] = { ... } end,
    { clock = clock, time = 0.001, warmup = 0, loop = true })
  test.eq(type(given[1][1]), "number")
end)
