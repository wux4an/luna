# Spec: `@std.random`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-1-data.md`](../../tasks/archive/std-maps/std-1-data.md)
(id `std-random`).

## Objective

Good randomness without thinking about it: a fast, seedable,
reproducible generator for simulations, tests and games, and the system's
cryptographically secure generator for tokens and keys — with the
everyday helpers (choice, shuffle, sample, weighted picks).

## API

```lua
local random = require("@std.random")

random.int(1, 6)                     --> a die roll (secure-seeded generator)
random.choice({"red", "green"})      --> one of them
local token = random.bytes(32)       --> 32 bytes from the system's CSPRNG

local rng = random.new(42)           -- reproducible: same seed, same numbers
rng:float()                          --> in [0, 1)
rng:shuffle(list)
```

### Generators

| Function | Result |
|---|---|
| `random.new(seed?)` | A **xoshiro256\*\*** generator; `seed` a number, int64 or string (hashed); without it, seeded from the system |
| `random.secure` | A generator object backed by the system's CSPRNG (same methods) |

The module-level functions use a default generator seeded once from the
system. `math.random` is left untouched.

### Methods (on generators; also module functions on the default one)

| Method | Result |
|---|---|
| `float()` | Uniform in [0, 1), 53 random bits |
| `int(a, b)` | Uniform integer in [a, b] (no modulo bias); int64 bounds give int64 |
| `bool(p?)` | `true` with probability `p` (0.5) |
| `normal(mean?, stdev?)` | Normal distribution (0, 1) |
| `choice(list)` | A random element (`nil` for an empty list) |
| `weighted(items)` | A key of `{key = weight}` (or an index of a list of weights), proportionally |
| `shuffle(list)` | Fisher–Yates in place; returns `list` |
| `sample(list, k)` | `k` distinct elements (new list) |
| `bytes(n)` | `n` random bytes |
| `seed(s)` | Re-seeds (not on `random.secure`) |

Module only: `random.bytes(n)`, `random.secure_int(a, b)` — always from
the CSPRNG.

## Behavior

- Reproducibility: the same seed gives the same sequence on every target
  and version (xoshiro256** seeded through SplitMix64, documented).
- Bad arguments raise (`int(5, 1)`, `sample(list, k > #list)`, negative
  weights, all-zero weights).
- The CSPRNG is `getrandom(2)` (no file descriptors, works in chroots).

## Technical design

Mixed module: the generator state and `getrandom` in C (`native.c`), the
helpers in Lua on top of `float`/`int`.

## Testing strategy

`tests/std/random_test.lua`: xoshiro256** reference outputs for known
seeds (and SplitMix64's), the same sequence in a binary under qemu
(cross-target reproducibility); ranges and bounds (including int64
bounds); `choice`/`shuffle`/`sample` properties; `weighted` frequencies
within tolerance over many draws; chi-square sanity of `int`; errors.

## Decisions

1. Seeding: the 64-bit seed goes through SplitMix64 four times to fill
   xoshiro256**'s state (Vigna's recommendation). A number seed must be an
   integer within ±2^53 (negative ones are their two's complement); an
   int64 gives its bits; a string is hashed with FNV-1a 64 first (no
   dependency on `@std.hash`). Reference outputs in the test were computed
   by an independent implementation of the reference code, which also
   reproduces the published outputs for state {1, 2, 3, 4} and
   SplitMix64(1234567).
2. `int(a, b)`: rejection sampling on the 64-bit output (`x >= 2^64 mod
   range`), then `x mod range`; the full 64-bit range takes the raw output.
   Number bounds give numbers, int64 bounds an int64 of their kind (mixing
   kinds raises).
3. `random.secure` reads `getrandom(2)` on every draw, with no buffer in
   the process: nothing to inherit or leak, and luna never forks a process
   that keeps running Lua.
4. The helpers are Lua functions on the generators' methods table (one
   implementation for seeded and secure generators). `weighted` walks the
   keys in a stable order (numbers, then by text) so a seeded generator
   picks the same key on every run. `normal` uses Box–Muller; it is as
   reproducible as `math.log`/`math.cos` (musl on every target).

## Success criteria

1. Seeded sequences are identical on every target.
2. No modulo bias in `int` (rejection sampling).
