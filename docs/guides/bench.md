---
title: Benchmark code
order: 30
---

# Benchmark code

`luna test --bench` runs the benchmarks of a project. It runs the files named `*_bench.lua` or `bench_*.lua`, one file at a time. Each benchmark reports how long one call takes and how many calls run each second.

## Write a benchmark

A benchmark file requires [`@std.bench`] and calls [`bench.add`] with a name and a function. Luna calls the function many times, and it prints one line for each benchmark:

```lua no-run
local bench = require("@std.bench")
local greet = require("greet")

bench.add("hello", function()
  greet.hello("Luna")
end)
```

Run the benchmarks of the project with `luna test --bench`:

```sh
luna test --bench
```

```text
tests/greet_bench.lua (1.35 s)
  hello               801 ns/op  ±12.6%  1 247 822 ops/s

1 benchmark(s) in 1 file(s), 0 failed (1.4 s)
```

The numbers depend on the machine and on what else it runs. Run the benchmark twice to see how much they change. The `±` value is the relative standard deviation of the samples.

## Compare several functions

[`bench.group`] runs its benchmarks one after another, and it prints them together when the group ends. The fastest one is marked. The others show how much slower they are.

```lua no-run
local bench = require("@std.bench")

bench.group("repeat", function()
  bench.add("with string.rep", function()
    local _ = string.rep("x", 10)
  end)
  bench.add("with table.concat", function()
    local parts = {}
    for i = 1, 10 do parts[i] = "x" end
    local _ = table.concat(parts)
  end)
end)
```

## Read the numbers in code

[`bench.run`] measures a function and returns the statistics. It prints nothing. The result has the fields `mean` (seconds per call), `ops` (calls per second), `rsd` (the relative standard deviation in percent), `samples` and `iterations`.

```lua no-run
local bench = require("@std.bench")

local result = bench.run(function()
  local parts = {}
  for i = 1, 10 do parts[i] = "x" end
  local _ = table.concat(parts)
end)
print(result.ops > 0)
```

## Benchmark a loop

With `loop = true`, luna calls the function once for each sample, with a count `n`. The function runs the `n` iterations itself. Use this form when setup code must stay out of the timed loop.

```lua no-run
local bench = require("@std.bench")

bench.add("fill", function(n)
  local t = {}
  for i = 1, n do t[i] = i end
end, { loop = true })
```

## What can go wrong

- `luna test --bench` prints `no benchmarks found` when no file matches `*_bench.lua` or `bench_*.lua`. A test file is not run as a benchmark.
- Benchmarks run one file at a time. Each file has no time limit unless you pass `--timeout`.
- A benchmark that runs too short gives numbers with a large `±` value. Give the function more work per call, or use `loop = true`.

## See also

- [Organize and filter tests](tests.md): the test files that `luna test` runs by default.
- [`@std.bench`]: the options of each function and the fields of a result.
