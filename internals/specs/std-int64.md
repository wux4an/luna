# Spec: `@std.int64`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-1-data.md`](../../tasks/archive/std-maps/std-1-data.md)
(id `std-int64`).

## Objective

Exact 64-bit integers in Lua 5.1, whose numbers are doubles exact only to
2^53: IDs, file offsets, SQLite rowids, timestamps in nanoseconds,
binary formats, 64-bit hashes. Values behave like numbers as far as Lua
5.1 allows.

## API

```lua
local int64 = require("@std.int64")

local id = int64("9007199254740993")       -- signed, from a string
print(id + 1)                               --> 9007199254740994
print(id * 2 == int64("18014398509481986")) --> true
local h = int64.unsigned("0xcbf29ce484222325")
print(h:tohex())                            --> cbf29ce484222325
local seen = {[id] = true}
print(seen[int64("9007199254740993")])      --> true (interned)
```

### Construction

| Function | Result |
|---|---|
| `int64(v)` / `int64.signed(v)` | A signed value |
| `int64.unsigned(v)` | An unsigned value |
| `int64.is(v)` | Whether `v` is an int64 (either kind) |
| `int64.from_bytes(s, opts?)` | From 8 bytes; `opts.endian` (`"little"` default, `"big"`), `opts.unsigned` |

`v` may be a number (must be an integer within ±2^53, else `invalid`), a
string (decimal, `0x` hex, optional sign, `_` separators; out of range
is `invalid`), or another int64 (converted).

Constants: `int64.max`, `int64.min`, `int64.umax`, `int64.zero`.

### Operations

- Arithmetic operators `+ - * / % ^`(integer power) and unary `-` work
  between two int64 of the same kind or an int64 and a number; the result
  has the int64's kind. Overflow wraps (two's complement), as in C and Go.
  `/` is integer division truncating toward zero; division by zero
  raises.
- `==` and table keys: values are **interned** (one userdata per kind and
  value, weak cache), so equal values are the same object.
- `<`, `<=` work between two int64. **Lua 5.1 never calls `__lt`/`__le`
  when one operand is a number**: `x < 10` raises Lua's own "attempt to
  compare number with userdata"; write `x < int64(10)` or `x:lt(10)`.
  Likewise `int64(10) == 10` is `false` (different types).
- Methods (accept numbers too): `x:lt(y)`, `x:le(y)`, `x:cmp(y)` (-1/0/1),
  `x:band(y)`, `x:bor(y)`, `x:bxor(y)`, `x:bnot()`, `x:lshift(n)`,
  `x:rshift(n)`, `x:arshift(n)`, `x:rol(n)`, `x:ror(n)`, `x:abs()`,
  `x:udiv(y)`/`x:umod(y)` (unsigned division on signed values).

### Conversion

| Method | Result |
|---|---|
| `tostring(x)` / `x:tostring(base?)` | Decimal (or base 2–36) |
| `x:tohex(width?)` | The low `width` hex digits (default and at most 16), two's complement; negative `width` gives upper case (like `bit.tohex`) |
| `x:tonumber()` | A number; `nil, message, "invalid"` if it is not exact (beyond 2^53) |
| `x:tobytes(opts?)` | 8 bytes, `opts.endian` |
| `x:signed()` / `x:unsigned()` | The same 64 bits reinterpreted |
| `x:is_unsigned()` | Boolean |

## Behavior

- Mixing a signed and an unsigned int64 in one operation raises (convert
  explicitly), like Go.
- A number operand of an operator must be an integer within ±2^53, else
  the operation raises. `lt`, `le` and `cmp` compare with any number
  exactly (`x:lt(10.5)`, `x:cmp(2 ^ 63)`); `nan` is unordered (`lt`/`le`
  are false, `cmp` raises).
- `%` is the remainder of the truncating division: it has the dividend's
  sign (`int64(-7) % 2 == int64(-1)`), as in C and Go, unlike Lua's `%`
  on numbers.
- `int64.signed(v)`/`int64.unsigned(v)` convert an int64 of the other kind
  by value (out of range is `invalid`); `:signed()`/`:unsigned()`
  reinterpret the bits.
- `json.encode` writes an int64 as a number (exact); `string.format("%d",
  x)` does not work in Lua 5.1 — `tostring(x)` does.
- Programming errors raise (wrong types); `invalid` input values return
  `nil, message, "invalid"` from constructors.

## Technical design

Native module: a userdata holding the 64-bit value and its kind; the
intern cache is a weak-valued table in the registry keyed by kind + 8
bytes. The userdata layout, `luna_int64_test`, `luna_int64_push` (which
interns) and `luna_int64_format` are in the header-only `src/std/int64.h`,
shared with other native modules (json writes int64 values exactly) like
`errors.h`: no module links against another. Arithmetic in C on `int64_t`/`uint64_t` with wrap-around via
unsigned arithmetic (no undefined behavior).

## Testing strategy

`tests/std/int64_test.lua`: construction from every accepted form and the
invalid ones; arithmetic at the limits (wrap-around at max/min, umax);
division and modulo signs; interning (`==`, table keys, many values and
garbage collection); comparisons and the `x < 10` error; bit operations;
every conversion; mixing kinds raises; byte round trips in both
endiannesses. Runs as a binary on the three targets.

## Success criteria

1. Every operation is exact over the full 64-bit range.
2. `==` and table keys behave like numbers for equal values.

## Decisions

1. Interned userdata (not tables, not strings): identity equality gives
   `==` and table keys for free in Lua 5.1, which has no `__eq` between
   different userdata objects that would also work for keys.
2. Separate signed and unsigned kinds, like Go, instead of one type with
   unsigned methods only.
3. The comparison error is Lua's: `luaV_lessthan` raises as soon as the
   operand types differ, before looking for metamethods (not even a
   metatable for numbers would reach `__lt`), so the message cannot be
   customized. The exact comparisons with numbers live in `lt`/`le`/`cmp`.
4. The shared C API is at the top of `src/std/` (not in
   `src/std/int64/`): the top-level headers are part of the cache key of
   every native module that `luna build` compiles.
