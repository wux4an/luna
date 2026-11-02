# Spec: `@std.bit`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-1-data.md`](../../tasks/archive/std-maps/std-1-data.md)
(id `std-bit`).

## Objective

Bitwise operations for Lua 5.1, which has none, with the API of LuaJIT's
`bit` module so code written for LuaJIT (and the libraries that target it)
runs unchanged.

## API

```lua
local bit = require("@std.bit")

bit.band(0xff00, 0x0ff0)          --> 3840 (0x0f00)
bit.bor(1, 2, 4)                  --> 7
bit.lshift(1, 31)                 --> -2147483648
bit.tohex(bit.bnot(0))            --> "ffffffff"
```

| Function | Result |
|---|---|
| `bit.tobit(x)` | `x` normalized to a signed 32-bit number (`tobit(0xffffffff)` → `-1`) |
| `bit.tohex(x, n?)` | `x` as `n` hex digits (default 8); negative `n` gives upper case |
| `bit.bnot(x)` | Bitwise NOT |
| `bit.band(x, ...)`, `bit.bor(x, ...)`, `bit.bxor(x, ...)` | AND, OR, XOR of one or more values |
| `bit.lshift(x, n)`, `bit.rshift(x, n)`, `bit.arshift(x, n)` | Logical left, logical right, arithmetic right shift; `n` taken modulo 32 |
| `bit.rol(x, n)`, `bit.ror(x, n)` | Rotations; `n` modulo 32 |
| `bit.bswap(x)` | Byte swap |

## Behavior (exactly LuaJIT's)

- Arguments are converted to 32-bit integers by taking the number modulo
  2^32 (rounding non-integers as LuaJIT does: to the nearest integer, ties
  to even); results are **signed** 32-bit numbers.
- A non-number argument raises (`bad argument #1 to 'band' (number
  expected, got string)`).
- 64-bit operations are not here: they are methods of `@std.int64`
  (`x:band(y)`, `x:lshift(n)`…).

## Testing strategy

`tests/std/bit_test.lua`: LuaJIT's documented examples and its test
vectors for every function (wrap-around, negative inputs, shifts ≥ 32,
non-integers, `tohex` widths and case), variadic `band`/`bor`/`bxor`,
errors. Runs as a binary on the three targets.

## Success criteria

1. Every result matches LuaJIT's `bit` for the same inputs.

## Decisions

1. LuaJIT's API and semantics (signed 32-bit results) rather than Lua
   5.3's operators or `bit32`: the most used in the Lua ecosystem.
