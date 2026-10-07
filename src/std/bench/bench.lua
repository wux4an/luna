-- @std.bench: benchmarks (docs/specs/std-bench.md). Each one warms up,
-- picks an iteration count so a sample takes ~10 ms, collects samples for
-- `time` seconds and reports the mean per operation, its relative standard
-- deviation and operations per second. `luna test --bench` runs the
-- *_bench.lua and bench_*.lua files.

---@class std.bench
---@overload fun(name: string, fn: fun(n?: integer), opts?: std.bench.options)
local bench = setmetatable({}, {__call = function(self, name, fn, opts) return self.add(name, fn, opts) end})

---@class std.bench.options
---@field time? number seconds of samples per benchmark (default 1)
---@field warmup? number seconds of warmup (default 0.2)
---@field min_iterations? integer per sample (default 1)
---@field loop? boolean `fn(n)` runs the `n` iterations itself (to keep setup out of the loop)
---@field clock? fun(): number seconds, increasing (time.monotonic; for tests)

---@class std.bench.result
---@field name string
---@field mean number seconds per operation
---@field rsd number relative standard deviation of the samples, in percent
---@field ops number operations per second
---@field iterations integer per sample
---@field samples integer

local OPTION_KEYS = {time = true, warmup = true, min_iterations = true, loop = true, clock = true}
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

---Measures `fn` and returns its statistics (without printing).
---
---```lua
---local r = bench.run(function() table.concat(parts) end)
---print(r.mean, r.rsd, r.ops)
---```
---@param fn fun(n?: integer)
---@param opts? std.bench.options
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
    return {mean = mean, rsd = mean > 0 and deviation / mean * 100 or 0, ops = mean > 0 and 1 / mean or math.huge,
            iterations = iterations, samples = #samples}
end

-- 41.2 µs: three significant digits and a unit.
local function duration(seconds)
    local units = {{1, "s"}, {1e-3, "ms"}, {1e-6, "µs"}, {1e-9, "ns"}}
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

---Benchmarks a function and prints its line (in a group, the group
---prints them together at its end, compared). `fn` is called once per
---iteration, or once per sample with the iteration count if `opts.loop`.
---Returns the statistics.
---
---```lua
---bench("decode", function() json.decode(doc) end)
---bench("concat", function(n) local t = {} for i = 1, n do t[i] = "x" end table.concat(t) end, {loop = true})
---```
---@param name string
---@param fn fun(n?: integer)
---@param opts? std.bench.options
---@return std.bench.result?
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

---Benchmarks compared with each other: their lines are printed together
---when `fn` returns, the fastest marked and the others relative to it.
---`opts` apply to each benchmark of the group.
---
---```lua
---bench.group("encode", function()
---    bench("compact", function() json.encode(value) end)
---    bench("pretty", function() json.encode(value, {pretty = true}) end)
---end)
---```
---@param name string
---@param fn fun()
---@param opts? std.bench.options
---@return std.bench.result[]
function bench.group(name, fn, opts)
    if group then
        error("bench.group: groups cannot be nested", 2)
    end
    group = {name = name, results = {}, opts = check_options(opts, "bench.group")}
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
