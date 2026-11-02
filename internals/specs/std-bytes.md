# Spec: `@std.bytes`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-1-data.md`](../../tasks/archive/std-maps/std-1-data.md)
(id `std-bytes`).

## Objective

Read and write binary data: Lua 5.3's `string.pack`/`unpack` formats in
Lua 5.1 (with exact 64-bit integers through `@std.int64`), a buffer to
build binary data efficiently, and the byte helpers strings lack.

## API

```lua
local bytes = require("@std.bytes")

local header = bytes.pack("<I4 I2 s1", 0xcafebabe, 3, "luna")
local magic, version, name, next_pos = bytes.unpack("<I4 I2 s1", header)

local buf = bytes.buffer()
buf:write_u32(1, "big"):write("payload"):write_u8(0)
local data = buf:tostring()
```

### Pack and unpack (Lua 5.3 formats)

| Function | Result |
|---|---|
| `bytes.pack(fmt, ...)` | The packed string |
| `bytes.unpack(fmt, s, pos?)` | The values, then the position after them |
| `bytes.packsize(fmt)` | The size of a fixed-size format |

Formats, as in Lua 5.3: `<` `>` `=` endianness, `![n]` alignment, `b`/`B`
(signed/unsigned char), `h`/`H`, `i[n]`/`I[n]` (1–16 bytes, default
`int`), `l`/`L`, `j`/`J` (64-bit), `T` (`size_t`), `f`, `d`, `n`
(number), `s[n]` (string with an n-byte length prefix), `z` (zero
terminated), `x` (padding byte), `Xop` (align to op), spaces ignored.

- Integers of 7 bytes or more unpack as **int64** (`j`, `J`, `i8`, `I8`…);
  smaller ones as numbers. `pack` accepts numbers (exact integers) or
  int64 for any integer format.
- A value that does not fit its format, a string too short to unpack, or
  a malformed format raises, as in Lua 5.3 (they are programming errors);
  `bytes.unpack` of data that is too short raises with the position.

### Buffer

`bytes.buffer(initial?)` → a growable byte buffer:

| Method | Result |
|---|---|
| `buf:write(...)` | Appends strings and numbers (as text, like `io.write`); returns `buf` |
| `buf:write_u8/u16/u32/u64(v, endian?)`, `write_i8/i16/i32/i64`, `write_f32/f64` | Appends one value (`endian` `"little"` default or `"big"`); returns `buf` |
| `buf:pack(fmt, ...)` | Appends `bytes.pack(fmt, ...)` |
| `buf:len()` / `#buf` | Size in bytes |
| `buf:tostring()` | The contents |
| `buf:sub(i, j?)` | Like `string.sub` on the contents |
| `buf:clear()` | Empties it (keeps the memory) |

A reader over a string: `bytes.reader(s)` with `read(n)`, `read_u8…u64`,
`read_i8…i64`, `read_f32/f64` (with endianness), `unpack(fmt)`, `pos()`,
`seek(pos)`, `remaining()`; reading past the end returns
`nil, message, "invalid"` (data from outside is expected to be malformed
sometimes).

### Helpers

| Function | Result |
|---|---|
| `bytes.xor(a, b)` | Bytewise XOR of two strings of the same length |
| `bytes.find(s, sub, init?)` | Plain find (no patterns), like `string.find(s, sub, init, true)` |
| `bytes.split(s, sep)` | Plain split into an array |
| `bytes.starts_with(s, p)`, `bytes.ends_with(s, p)` | Booleans |
| `bytes.reverse(s)` | Bytes reversed |
| `bytes.count(s, sub)` | Non-overlapping occurrences |

## Technical design

Native: the pack/unpack engine is ported from Lua 5.3's `lstrlib.c`
(MIT) to Lua 5.1 and to int64 for integers wider than 53 bits. It is
adapted code, not a verbatim copy, so it lives in `src/std/bytes/` with
Lua's copyright noted (not fetched). The buffer is a userdata with a
growable block.

## Testing strategy

`tests/std/bytes_test.lua`: Lua 5.3's test suite cases for `string.pack`
(`tpack.lua`) adapted; 64-bit values through int64; every buffer and
reader method; endianness; errors (bad format, overflow, short data with
the reader). Runs as a binary on the three targets (one big-endian check
through explicit `>` formats, since every target is little-endian).

## Success criteria

1. `bytes.pack`/`unpack` match Lua 5.3's results for the same formats
   (integers wider than 53 bits as int64).

## Decisions

1. Lua 5.3's format language rather than a new one: documented and known.
2. Buffer and reader as separate types: building and parsing have
   different needs (the reader returns errors, the buffer raises).
3. Unsigned formats of 7 bytes or more unpack as **unsigned** int64:
   `unpack("<J", pack("<j", -1))` is `int64.umax`, where Lua 5.3 gives
   `-1` (it has only signed integers). Packing a negative value with an
   unsigned format raises at every size (Lua 5.3 lets `J` take
   negatives).
4. Numbers given to integer formats follow `@std.int64`'s rule: integers
   within ±2^53, else the call raises and points to int64 (Lua 5.3 accepts
   any float with an exact integer value).
5. A `z` string without its terminating zero is a data error ("unfinished
   string"), as in Lua 5.4; Lua 5.3.6 read past it.
6. The module is mixed: the reader and the plain-text helpers (`find`,
   `split`, `count`) are Lua over the core's `try_unpack`, which returns
   data errors instead of raising and still raises on a bad format. The
   reader's `pos`/`seek` are offsets from the start (0 to the size), like
   `file:seek`. `bytes.split(s, "")` splits into bytes and
   `bytes.count(s, "")` is `#s + 1`, as in Go.
