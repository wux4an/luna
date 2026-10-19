# Spec: `@std.uuid`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-1-data.md`](../../tasks/archive/std-maps/std-1-data.md)
(id `std-uuid`).

## Objective

Unique identifiers: UUID v4 (random) and v7 (time-ordered, RFC 9562),
parsing and validation, and ULIDs.

## API

```lua
local uuid = require("@std.uuid")

uuid.v4()                         --> "3f8e2a9c-…" (lowercase, canonical)
uuid.v7()                         --> time-ordered: sorts by creation time
uuid.parse("3F8E2A9C-…")          --> {version = 4, variant = "rfc", bytes = "…", time = nil}
uuid.valid("not-a-uuid")          --> false
uuid.ulid()                       --> "01J…" (26 characters, Crockford base32)
```

| Function | Result |
|---|---|
| `uuid.v4()` | A random UUID (CSPRNG) |
| `uuid.v7()` | Unix milliseconds + random; monotonic within the process (RFC 9562 §6.2, monotonic random: the random bits are incremented when two calls share a millisecond) |
| `uuid.parse(s)` | `{version, variant, bytes, time}` (`time` in seconds for v7, from its timestamp); accepts upper case, braces, `urn:uuid:`; `nil, message, "invalid"` otherwise |
| `uuid.valid(s)` | Boolean |
| `uuid.format(bytes)` | 16 bytes → canonical string |
| `uuid.nil_uuid`, `uuid.max_uuid` | The all-zeros and all-ones UUIDs |
| `uuid.ulid(opts?)` | A ULID; `opts.time` (seconds) for a given time; monotonic within a millisecond |
| `uuid.parse_ulid(s)` | `{time, bytes}` or `invalid` |

## Testing strategy

`tests/std/uuid_test.lua`: format and version/variant bits of v4 and v7;
v7 and ULID ordering across many quick calls (strictly increasing);
RFC 9562's v7 example parsed; parse of every accepted form and of
malformed ones; ULID spec examples; uniqueness of 100 000 values. Runs as
a binary on the three targets.

## Success criteria

1. Bits per RFC 9562; v7 and ULID strictly increasing within a process.

## Decisions

1. A Lua module over `@std.random` (CSPRNG bytes) and `@std.time`: no
   native code of its own.
2. v7 keeps 74 random bits (`rand_a` and `rand_b`) and adds one to them
   when a call shares the previous millisecond or the clock went back;
   if they overflow, the timestamp moves forward one millisecond. That is
   RFC 9562 §6.2's "monotonic random" (the draft called it method 3,
   which is the clock-precision method). ULIDs do the same with their 80
   random bits.
3. Times are rounded to the millisecond: `time.now() * 1000` and
   `opts.time * 1000` are not exact in binary.
4. `uuid.parse` accepts exactly the canonical form, upper case, `{…}` and
   `urn:uuid:` (case-insensitive prefix); 32 hex digits without dashes are
   invalid. `variant` follows RFC 9562's table: `ncs` (0xxx), `rfc`
   (10xx), `microsoft` (110x), `future` (111x).
5. `uuid.ulid({time = t})` is outside the monotonic sequence: it is a
   fresh value for that time.
6. The ULID's 48-bit time is exactly its first 10 characters and the 80
   random bits two groups of 8, so encoding and decoding work on numbers
   below 2^53 (exact in a double) with no bit operations.
