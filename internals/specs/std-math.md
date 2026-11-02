# Spec: `@std.math`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-math`).

## Objective

The arithmetic and statistics helpers that Lua's `math` lacks, with
exact definitions (rounding mode, percentile method) instead of each
program guessing.

## API

```lua
local math2 = require("@std.math")

math2.round(2.5)              --> 3      (half away from zero)
math2.round(1.2345, 2)        --> 1.23
math2.clamp(15, 0, 10)        --> 10
math2.gcd(12, 18), math2.lcm(4, 6)
math2.lerp(0, 10, 0.25)       --> 2.5
math2.mean({1, 2, 3, 4})      --> 2.5
math2.percentile(latencies, 99)
```

| Function | Result |
|---|---|
| `round(x, digits?, mode?)` | `mode`: `"half_away"` (default), `"half_even"`, `"floor"`, `"ceil"`, `"trunc"` |
| `clamp(x, lo, hi)`, `sign(x)`, `lerp(a, b, t)`, `inverse_lerp(a, b, x)`, `remap(x, a1, b1, a2, b2)` | |
| `gcd(a, b, ...)`, `lcm(a, b, ...)`, `is_integer(x)`, `is_nan(x)`, `is_inf(x)`, `is_finite(x)`, `approx_equal(a, b, rel?, abs?)` | |
| `sum(list)` | Compensated (Kahan–Neumaier) sum |
| `mean`, `median`, `mode`, `variance(list, sample?)`, `stdev(list, sample?)`, `percentile(list, p)`, `quantiles(list, n)`, `min(list)`, `max(list)`, `minmax(list)` | Statistics over numbers |

## Behavior

- `percentile` uses linear interpolation between closest ranks (the
  "type 7" method of R and NumPy's default).
- Statistics of an empty list raise; NaN propagates.
- `variance`/`stdev` are the population's unless `sample = true`.
- Integers beyond 2^53 are not handled here (`@std.int64` is for that).

## Technical design

Pure Lua.

## Testing strategy

`tests/std/math_test.lua`: rounding modes at .5 boundaries and negative
numbers; gcd/lcm with zero and negatives; statistics against values
computed independently (NumPy's documented results); Kahan sum on
values whose naive sum loses precision. Runs as a binary.

## Success criteria

1. `percentile` matches NumPy's default method on the test vectors.

## Decisions

1. Named `@std.math` (it complements, never replaces, Lua's `math`);
   the examples bind it as `math2`.
2. Rounding compares the fraction `y - floor(y)` (exact for doubles)
   instead of `floor(y + 0.5)`, which rounds 0.49999999999999994 up.
   With `digits`, the binary value is rounded (1.005 → 1.0, as Python).
3. `mode` returns the first value seen among the most frequent ones;
   `gcd`/`lcm` take any number of integers and are non-negative.
4. `approx_equal` is Python's `math.isclose` (relative 1e-9, absolute 0
   by default).
