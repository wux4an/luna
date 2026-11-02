# Spec: `@std.toml` additions (round 2)

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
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
2. `@std.toml` became a mixed module: `toml.lua` (`encode`, `date`,
   `array`) over the core `@std.toml.native` (tomlc17's decoder). Its
   users (`luna.cmd.lib.config`) are unchanged.
3. `toml.array` stays the metatable of decoded arrays (round 1:
   `getmetatable(v) == toml.array`) and is also callable, through a
   `__call` on it, to mark a table: one name for both uses.
4. Lua 5.1 has one number type: a float with an integer value (`3.0`)
   is written as an integer (`3`); it decodes to the same Lua value.
   Other floats use the shortest of `%.15g`–`%.17g` that reads back
   exactly, with `.0` added when needed so they stay floats.
5. Keys are sorted by their bytes and written bare when they are
   `[A-Za-z0-9_-]+`, else as basic strings. Sections are separated by an
   empty line; inline tables are `{ k = v }`; strings with a line break
   are multi-line basic strings (`"""` then a line break, which TOML
   drops), with quotes, backslashes and control characters escaped.
6. A list whose items are all tables (not lists, not dates) becomes
   `[[…]]`; any other list is inline, with inline tables for table
   items. `opts.indent` indents a section's header and body by its depth
   minus one.
7. Errors raise with the key path (`a.b`, `servers[2].port`): functions,
   other userdata, cycles, lists with holes or with other keys, non-string
   keys, strings that are not UTF-8, unsigned int64 values beyond
   int64's range, and a top-level list.
8. Tests: every valid document of toml-test 2.2.0 (in `build/testdata/`)
   that tomlc17 decodes is encoded and decoded again to the same value.
