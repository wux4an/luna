-- Measures how fast code runs: a warmup, then samples whose mean time per
-- operation, deviation and operations per second are reported.
--
-- A benchmark is a call of this module with a name and a function. Files
-- named `*_bench.lua` or `bench_*.lua` run with `luna test --bench`, one file
-- at a time, and print one line per benchmark. A group compares its
-- benchmarks with each other. A program can measure without printing, with
-- [`bench.run`]. A difference smaller than the reported deviation is noise.
--
-- # Examples
--
-- ```lua
-- # local json = require("@std.json")
-- # local value = { name = "Ada", tags = { "math", "code" } }
-- bench.group("encode", function()
--   bench("compact", function() json.encode(value) end, { time = 0.05 })
--   bench("pretty", function() json.encode(value, { pretty = true }) end, { time = 0.05 })
-- end)
-- ```

-- (Developer notes: the `luna test --bench` side is src/cmd/test/; the spec is
-- internals/specs/std-bench.md. `bench._configure` is set by that command.)

--- Benchmarks a function under a name: calling the module is [`bench.add`].
---
--- # Examples
---
--- ```lua
--- # local json = require("@std.json")
--- # local doc = json.encode({ 1, 2, 3 })
--- bench("decode", function() json.decode(doc) end, { time = 0.05 })
--- ```
---@class std.bench
---@overload fun(name: string, fn: fun(n: integer)|fun(), opts?: std.bench.options): std.bench.result?
local bench = setmetatable({}, { __call = function(self, name, fn, opts) return self.add(name, fn, opts) end })

--- The options of a benchmark: how long it measures and how it runs.
---
--- # Examples
---
--- ```lua
--- local options = { time = 0.05, min_iterations = 10 }
--- local r = bench.run(function() end, options)
--- r.iterations >= 10 --> true
--- ```
---@class std.bench.options
---@field time? number seconds of samples per benchmark (default 1)
---@field warmup? number seconds of warmup (default 0.2)
---@field min_iterations? integer per sample (default 1)
---@field loop? boolean `fn(n)` runs the `n` iterations itself (to keep setup out of the loop)
---@field clock? fun(): number seconds, increasing (time.monotonic; for tests)

--- The statistics of one benchmark, as [`bench.run`] returns them.
---
--- # Examples
---
--- ```lua
--- local r = bench.run(function() end, { time = 0.05 })
--- r.mean >= 0 --> true
--- r.samples >= 5 --> true
--- ```
---@class std.bench.result
---@field name? string the name given by [`bench.add`]; `nil` from [`bench.run`]
---@field mean number seconds per operation
---@field rsd number relative standard deviation of the samples, in percent
---@field ops number operations per second
---@field iterations integer operations per sample
---@field samples integer the number of samples taken (at least 5)

local OPTION_KEYS = { time = true, warmup = true, min_iterations = true, loop = true, clock = true }
local SAMPLE = 0.01 -- seconds a sample aims at

local function check_options(opts, func)
  opts = opts or {}
  if type(opts) ~= "table" then
    error(("bad argument to '%s' (options table expected, got %s)"):format(func, type(opts)), 3)
  end
  for key in pairs(opts) do
    if not OPTION_KEYS[key] then
      error(("%s: unknown option '%s'"):format(func, tostring(key)), 3)
    end
  end
  return opts
end

-- Runs fn for n iterations; -> seconds taken.
local function timed(fn, n, loop, clock)
  local start = clock()
  if loop then
    fn(n)
  else
    for _ = 1, n do fn() end
  end
  return clock() - start
end

--- Measures `fn` and returns its statistics, without printing.
---
--- Runs a warmup, then samples the operation until `time` seconds are spent,
--- with at least 5 samples. Calls `collectgarbage("collect")` first.
---
--- `fn` is called with **no arguments**, once per operation: the module
--- picks how many times (`iterations`) and calls it in a loop. Only with
--- `opts.loop = true` does `fn` receive `n`, the number of operations to run
--- itself, so that setup stays out of the measured loop.
---
--- # Examples
---
--- ```lua
--- # local parts = {"a", "b"}
--- local r = bench.run(function() table.concat(parts) end, { time = 0.05 })
--- r.samples >= 5 --> true
--- r.ops > 0 --> true
--- ```
---
--- With at least 1000 operations per sample:
---
--- ```lua
--- # local parts = {"a", "b"}
--- local r = bench.run(function() table.concat(parts) end, { time = 0.05, min_iterations = 1000 })
--- r.iterations >= 1000 --> true
--- ```
---
--- `fn` gets no arguments, unless `loop` is set, which gives it `n`:
---
--- ```lua
--- local seen = "none"
--- bench.run(function(...) seen = select("#", ...) end, { time = 0.01, warmup = 0 })
--- seen --> 0
--- local count = 0
--- bench.run(function(n) count = n end, { time = 0.01, warmup = 0, loop = true })
--- count >= 1 --> true
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function, or `opts` has a key that is not an option.
---
--- ```lua should-raise
--- bench.run(function() end, { speed = 1 })
--- ```
---
--- # Notes
---
--- - Does not yield: other tasks do not run while it measures.
---@param fn fun(n: integer)|fun() the operation: called with no arguments, once per iteration; with `opts.loop = true`, called with `n` and it runs the `n` iterations itself
---@param opts? std.bench.options how to measure
---@return std.bench.result
function bench.run(fn, opts)
  if type(fn) ~= "function" then
    error(("bad argument #1 to 'run' (function expected, got %s)"):format(type(fn)), 2)
  end
  opts = check_options(opts, "bench.run")
  local clock = opts.clock or require("@std.time").monotonic
  local budget, warmup = opts.time or 1, opts.warmup or 0.2
  local min_iterations = opts.min_iterations or 1
  collectgarbage("collect")
  -- Warmup: doubling runs until the warmup time is spent; the last one
  -- gives the time of one operation.
  local n, spent, per_op = 1, 0, nil
  repeat
    local took = timed(fn, n, opts.loop, clock)
    spent = spent + took
    if took > 0 then per_op = took / n end
    n = n * 2
  until spent >= warmup
  per_op = per_op or SAMPLE
  local iterations = math.max(min_iterations, math.floor(SAMPLE / per_op + 0.5), 1)
  -- Samples until the budget is spent (at least 5).
  local samples, total = {}, 0
  repeat
    local took = timed(fn, iterations, opts.loop, clock)
    samples[#samples + 1] = took / iterations
    total = total + took
  until total >= budget and #samples >= 5
  local sum = 0
  for _, s in ipairs(samples) do sum = sum + s end
  local mean = sum / #samples
  local squares = 0
  for _, s in ipairs(samples) do squares = squares + (s - mean) ^ 2 end
  local deviation = #samples > 1 and math.sqrt(squares / (#samples - 1)) or 0
  return {
    mean = mean,
    rsd = mean > 0 and deviation / mean * 100 or 0,
    ops = mean > 0 and 1 / mean or math.huge,
    iterations = iterations,
    samples = #samples,
  }
end

-- 41.2 µs: three significant digits and a unit.
local function duration(seconds)
  local units = { { 1, "s" }, { 1e-3, "ms" }, { 1e-6, "µs" }, { 1e-9, "ns" } }
  for _, unit in ipairs(units) do
    if seconds >= unit[1] or unit[2] == "ns" then
      local value = seconds / unit[1]
      local text = value >= 100 and ("%.0f"):format(value) or value >= 10 and ("%.1f"):format(value)
        or ("%.2f"):format(value)
      return text .. " " .. unit[2]
    end
  end
end

-- 24 270: thousands separated by spaces.
local function thousands(n)
  local text = ("%.0f"):format(n)
  local out = text:reverse():gsub("(%d%d%d)", "%1 "):reverse()
  return (out:gsub("^ ", ""))
end

local NAME_WIDTH = 18

-- Characters, not bytes (µ takes two).
local function length(s)
  return #s - select(2, s:gsub("[\128-\191]", ""))
end

local function line(indent, name, result, note)
  local padded = name .. (" "):rep(math.max(NAME_WIDTH - #indent - length(name), 1))
  local time_text = duration(result.mean)
  local text = ("%s%s%s%s/op  ±%.1f%%  %s ops/s"):format(indent, padded, (" "):rep(math.max(10 - length(time_text), 0)),
    time_text, result.rsd, thousands(result.ops))
  return note and (text .. "   " .. note) or text
end

-- The comparison of a group's results with its fastest one.
local function notes(results)
  local fastest
  for _, r in ipairs(results) do
    if not fastest or r.mean < fastest.mean then fastest = r end
  end
  local list = {}
  for i, r in ipairs(results) do
    if #results < 2 then
      list[i] = nil
    elseif r == fastest then
      list[i] = "fastest"
    else
      list[i] = ("%.2f× slower"):format(r.mean / fastest.mean)
    end
  end
  return list
end

local group -- {name, results, opts} while a group's function runs
local out = io.stdout
local filter -- set by `luna test --bench --filter`
bench._count = 0 -- benchmarks run, for `luna test --bench`

--- Benchmarks a function under `name` and prints its line; returns its statistics.
---
--- `fn` is called with no arguments, once per iteration. With `opts.loop`, it
--- is called with `n` and runs the `n` iterations
--- itself, so setup stays out of the loop. Inside [`bench.group`], the line
--- is printed when the group ends. Returns `nil` when `luna test --filter`
--- leaves the benchmark out.
---
--- # Examples
---
--- ```lua
--- # local json = require("@std.json")
--- # local doc = json.encode({ 1, 2, 3 })
--- bench.add("decode", function() json.decode(doc) end, { time = 0.05 })
--- ```
---
--- With `loop`, the function runs the iterations itself:
---
--- ```lua
--- bench.add("concat", function(n)
---  local parts = {}
---  for i = 1, n do parts[i] = "x" end
---  table.concat(parts)
--- end, { time = 0.05, loop = true })
--- ```
---
--- The statistics come back too:
---
--- ```lua
--- local r = bench.add("noop", function() end, { time = 0.05 })
--- r.name --> "noop"
--- r.samples >= 5 --> true
--- ```
---
--- # Raises
---
--- Raises if `name` is not a string, or `opts` has a key that is not an option.
---
--- ```lua should-raise
--- bench.add(1, function() end)
--- ```
---@param name string the name shown in the line
---@param fn fun(n: integer)|fun() the operation: called with no arguments, once per iteration; with `opts.loop = true`, called with `n` and it runs the `n` iterations itself
---@param opts? std.bench.options how to measure
---@return std.bench.result? result the statistics; `nil` when a filter leaves it out
function bench.add(name, fn, opts)
  if type(name) ~= "string" then
    error(("bad argument #1 to 'bench' (string expected, got %s)"):format(type(name)), 2)
  end
  local full = group and (group.name .. " > " .. name) or name
  if filter and not full:find(filter) then
    return nil
  end
  local merged = {}
  for key, value in pairs(group and group.opts or {}) do merged[key] = value end
  for key, value in pairs(check_options(opts, "bench")) do merged[key] = value end
  local result = bench.run(fn, merged)
  result.name = name
  bench._count = bench._count + 1
  if group then
    group.results[#group.results + 1] = result
  else
    out:write(line("  ", name, result), "\n")
    out:flush()
  end
  return result
end

--- Benchmarks compared with each other: their lines are printed together
--- when `fn` returns, the fastest marked and the others relative to it.
---
--- Groups cannot nest. `opts` apply to every benchmark of the group; an option
--- of a benchmark overrides it.
---
--- # Examples
---
--- ```lua
--- # local json = require("@std.json")
--- # local value = { name = "Ada" }
--- bench.group("encode", function()
---  bench("compact", function() json.encode(value) end, { time = 0.05 })
---  bench("pretty", function() json.encode(value, { pretty = true }) end, { time = 0.05 })
--- end)
--- ```
---
--- With options for every benchmark of the group:
---
--- ```lua
--- # local json = require("@std.json")
--- # local value = { name = "Ada" }
--- local results = bench.group("encode", function()
---  bench("compact", function() json.encode(value) end)
--- end, { time = 0.05 })
--- #results --> 1
--- ```
---
--- # Raises
---
--- Raises if a group is made inside another group.
---
--- ```lua should-raise
--- bench.group("outer", function()
---  bench.group("inner", function() end, { time = 0.05 })
--- end, { time = 0.05 })
--- ```
---@param name string the name of the group, shown above its lines
---@param fn fun() adds the group's benchmarks with [`bench`]
---@param opts? std.bench.options options for every benchmark of the group
---@return std.bench.result[] results the results of the group's benchmarks, in order
function bench.group(name, fn, opts)
  if group then
    error("bench.group: groups cannot be nested", 2)
  end
  group = { name = name, results = {}, opts = check_options(opts, "bench.group") }
  local ok, err = pcall(fn)
  local results = group.results
  group = nil
  if not ok then
    error(err, 0)
  end
  if #results > 0 then
    out:write("  ", name, "\n")
    local list = notes(results)
    for i, r in ipairs(results) do
      out:write(line("    ", r.name, r, list[i]), "\n")
    end
    out:flush()
  end
  return results
end

-- For `luna test --bench` (src/cmd/test/): the filter. Internal.
function bench._configure(options)
  filter = options.filter
  out = options.out or io.stdout
end

bench._duration, bench._thousands = duration, thousands

return bench
