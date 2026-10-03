# Spec: `@std.uuid`

Status: **draft**. Map: [`tasks/std-1-data.md`](../../tasks/std-1-data.md)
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
| `uuid.v7()` | Unix milliseconds + random; monotonic within the process (RFC 9562 method 3: a counter in the random bits when two calls share a millisecond) |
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
