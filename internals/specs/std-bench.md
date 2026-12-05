# Spec: `@std.bench` and `luna test --bench`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-bench`).

## Objective

Measure how fast code is, reliably enough to compare two versions:
warmup, enough iterations, statistics, and a readable comparison — run
with the test runner luna already has.

## API

`bench/json_bench.lua`:

```lua
local bench = require("@std.bench")
local json = require("@std.json")

local doc = make_document()
bench("decode", function() json.decode(doc) end)
bench.group("encode", function()
    bench("compact", function() json.encode(value) end)
    bench("pretty", function() json.encode(value, {pretty = true}) end)
end)
```

```
$ luna test --bench
bench/json_bench.lua
  decode            41.2 µs/op  ±1.8%   24 270 ops/s
  encode
    compact         12.9 µs/op  ±0.9%   77 519 ops/s   fastest
    pretty          15.1 µs/op  ±1.2%   66 225 ops/s   1.17× slower
```

| Function | Result |
|---|---|
| `bench(name, fn, opts?)` | A benchmark; `fn()` is called with no arguments once per iteration, and with `loop = true` as `fn(n)`, which runs the loop itself |
| `bench.group(name, fn)` | Benchmarks compared with each other |
| `bench.run(fn, opts?)` | Measure in a program (not under `luna test`): returns the statistics |

Options: `time` (target measuring time per benchmark, default 1 s),
`warmup` (default 0.2 s), `min_iterations`.

## Behavior

- Files `*_bench.lua` and `bench_*.lua` run only with
  `luna test --bench` (and `--filter`), one process per file, one file
  at a time (no `-j`: parallel runs disturb timings).
- Each benchmark warms up, picks an iteration count from the warmup so
  each sample takes ~10 ms, collects samples for `time` seconds and
  reports the mean per operation, the relative standard deviation and
  operations per second; `collectgarbage("collect")` runs between
  benchmarks.
- Timing uses `@std.time.monotonic`.

## Technical design

`@std.bench` is Lua; `luna test` gains `--bench` (discovery of bench
files, sequential children, the report).

## Testing strategy

`tests/std/bench_test.lua`: statistics on a fake clock (exact numbers),
iteration selection, groups and their comparison text; `tests/test/`:
`luna test --bench` discovery and output shape on a tiny bench file.
Runs as a binary (the module).

## Success criteria

1. Two runs of the same benchmark agree within their reported deviation
   on an idle machine.

## Decisions

1. Benchmarks are a mode of `luna test` (one runner, one discovery), not
   a separate command.

### Taken during implementation

2. **`opts.loop`** says that `fn(n)` runs the iterations itself: Lua 5.1
   cannot tell a function's number of parameters. Without it `fn` gets no
   arguments (2026-12-05: the annotation said `fun(n?: integer)`, which hid
   that; it is `fun(n: integer)|fun()` now and the docs say it).
3. **Bench files** are `bench_*.lua` and `*_bench.lua` that are not test
   files (`bench_test.lua` is a test). In a project, `--bench` searches
   the whole project; it runs one file at a time and without a time
   limit unless `--timeout` is given.
4. At least 5 samples; the mean, the relative standard deviation
   (sample) and operations per second; `opts.clock` for exact tests.
5. The iteration count rounds `10 ms / time per operation` to the
   nearest integer (a ceiling turns float noise into an extra iteration).
6. **Success criterion 1, measured** (2026-10-06, a quiet machine, a
   `table.concat` of 200 strings, 1 s each): three pairs of runs
   differed by 1.4 %, 1.1 % and 37 %, each within the deviation the runs
   reported (8–42 %): code that allocates is noisy (the collector), and
   the deviation says so.
