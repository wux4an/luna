# Spec: `@std.toml` additions (round 2)

Status: **draft**. Map: [`tasks/std-2-text.md`](../../tasks/std-2-text.md)
(id `std-toml-encode`). Extends [`std-toml.md`](std-toml.md).

## Objective

Write TOML (configuration files, `Luna.toml` from `luna init` and `luna
add`), and decode the integers that round 1 refused.

## API

```lua
local toml = require("@std.toml")

print(toml.encode({
    package = {name = "app", version = "0.1.0"},
    dependencies = {json = "^1.2"},
    servers = {{name = "a", port = 80}, {name = "b", port = 81}},
}))
--> [package]
--> name = "app"
--> version = "0.1.0"
-->
--> [dependencies]
--> json = "^1.2"
-->
--> [[servers]]
--> name = "a"
--> port = 80
--> ...

toml.encode({released = toml.date("2026-10-04")})   --> 'released = 2026-10-04\n'
```

| Addition | Result |
|---|---|
| `toml.encode(t, opts?)` | TOML 1.1 text; raises for values TOML cannot hold |
| `toml.array(t?)` | Marks a table as an array (returns it); decoded arrays carry the mark |
| `toml.date(text)` | A date or time value for `encode` (RFC 3339 offset date-time, local date-time, local date or local time); `nil, message, "invalid"` |
| `toml.decode` | Integers beyond ±2^53 (up to TOML's 64-bit limit) decode as `@std.int64` values instead of failing |

## `encode` rules

- Keys sorted; plain values first, then sub-tables as `[a.b]` sections,
  then lists of tables as `[[a]]`; bare keys when possible, quoted
  otherwise.
- Lists (tables with only keys 1..n) of tables become `[[…]]`; other
  lists are inline (`[1, 2]`).
- An empty Lua table is ambiguous: it encodes as an empty table
  (`[name]`), unless marked with `toml.array(t)`, which encodes `[]`.
  Arrays from `toml.decode` carry that mark, so documents round-trip.
- Strings: basic strings with escapes; multi-line strings as `"""…"""`.
- Numbers: integers as integers (int64 exactly), floats with a `.` or
  exponent, `inf`, `-inf`, `nan`.
- Dates only through `toml.date` values (decoded dates are strings, so a
  decoded document re-encodes them as strings unless converted).
- Cycles, functions, mixed-key tables (both list part and string keys)
  and `nil` holes in lists raise with the key path.
- `opts.indent` (sub-table indentation, default none).

## Technical design

Lua (`toml.lua` becomes mixed: the decoder stays native, tomlc17); the
int64 change is in the native decoder, through `std/int64.h`.

## Testing strategy

`tests/std/toml_test.lua` grows: `decode(encode(t))` equals `t` for
nested tables, lists of tables, every scalar type, int64 limits; the
exact text of a few documents (determinism); the toml-test suite's
encoder cases that apply; dates. Runs as a binary on the three targets.

## Success criteria

1. Every encoded document decodes back (with tomlc17) to the same value.

## Decisions

1. Decoded dates stay strings (round 1's decision); writing a date needs
   `toml.date`, so a string never silently turns into a date.
