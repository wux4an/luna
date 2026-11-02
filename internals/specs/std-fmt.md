# Spec: `@std.fmt`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-fmt`).

## Objective

Formatting for humans: a `string.format` that accepts any value, a
readable dump of any value for debugging, and the small formatters of
everyday output — sizes, numbers, ordinals, plurals and aligned text
tables.

## API

```lua
local fmt = require("@std.fmt")

fmt.format("%s has %d items: %v", "cart", 3, {"a", "b"})  --> 'cart has 3 items: {"a", "b"}'
fmt.printf("%-10s|\n", "日本")              -- width in terminal columns
print(fmt.inspect({name = "luna", tags = {"lua"}, self = nil}))
fmt.bytes(1536000)                          --> "1.5 MiB"
fmt.number(1234567.891, {decimals = 2})     --> "1,234,567.89"
fmt.ordinal(22)                             --> "22nd"
fmt.plural(3, "file")                       --> "3 files"
print(fmt.table({{"name", "size"}, {"a.txt", "1 KiB"}}, {header = true}))
```

### Formatting

| Function | Result |
|---|---|
| `fmt.format(spec, ...)` | Like `string.format`, plus: `%s` takes any value (`tostring`), `%v` any value as `fmt.inspect` on one line, `%q` any value as a Lua literal; `%d`/`%x` accept int64; widths count terminal columns |
| `fmt.printf(spec, ...)` | `fmt.format` written to stdout |

### Inspect

`fmt.inspect(value, opts?)` → a readable, valid-Lua-like text:
sorted keys (numbers, then strings, then others), arrays as lists,
strings quoted, `<cycle>` for a table already being printed, `<function>`,
`<thread>`, `<userdata>` (int64 values print as `int64(…)`), metatables
with `__tostring` shown through it. Options: `depth` (default 8, then
`{…}`), `indent` (`"  "`; `false` for one line), `color` (ANSI colors,
default off), `max_items` (per table, then `…`).

### Small formatters

| Function | Result |
|---|---|
| `fmt.bytes(n, opts?)` | `"1.5 MiB"` (IEC); `opts.si` for `"1.5 MB"`; `opts.decimals` (1) |
| `fmt.number(n, opts?)` | Thousands separators (`opts.separator` `","`, `opts.decimal` `"."`, `opts.decimals`) |
| `fmt.ordinal(n)` | English ordinal: `"1st"`, `"2nd"`, `"11th"`, `"23rd"` |
| `fmt.plural(n, singular, plural?)` | `"1 file"`, `"2 files"`; `plural` for irregular words |
| `fmt.table(rows, opts?)` | Columns aligned by terminal width; `opts.header` (first row is a header, with a rule), `opts.align` (per column `"left"`/`"right"`/`"center"`), `opts.border` (`"none"`, `"ascii"`, `"rounded"`) |

Durations are `@std.time`'s `time.format_duration`.

## Behavior

- Format specs keep `string.format`'s syntax; a wrong spec or a missing
  argument raises with the argument number, as `string.format` does.
- `inspect` never errors and never loops (cycles, deep nesting,
  `__tostring` that raises: printed as `<error in __tostring>`).
- English only for `ordinal` and `plural` (no locales in this round).

## Technical design

Lua module over `@std.utf8` (widths) and `@std.text` (padding);
`fmt.format` splits the spec, formats each directive with
`string.format` after converting the argument, and pads by columns.

## Testing strategy

`tests/std/fmt_test.lua`: every directive with every type, widths with
CJK, int64 with `%d`/`%x`; `inspect` of nested, cyclic, deep and mixed
tables, sorted output, one-line mode; bytes/number/ordinal/plural edge
cases (0, negatives, 11–13, large); tables with every border and
alignment. Runs as a binary on the three targets.

## Success criteria

1. `inspect` terminates for any value and its output is deterministic.

## Decisions

1. `inspect` is part of `fmt` (the map review): `%v` and `inspect` are
   the same dump.
2. Durations stay in `@std.time` (`format_duration`/`parse_duration`).
3. `inspect` writes a table on one line when it fits in 72 columns
   (minus its indentation), else one entry per line; the list part
   (keys 1..n) comes first, then numbers, strings and other keys in that
   order; identifiers that are Lua keywords are written `["end"]`.
   Numbers print in their shortest exact form (`%.14g` to `%.17g`);
   int64 values as `int64(N)` and `int64.unsigned(N)`. Colors: strings
   green, numbers yellow, booleans and `nil` magenta, `<…>` gray.
4. `%q` of a string is `string.format`'s; of a table, `inspect` on one
   line; of anything else, `tostring`.
5. `bytes` drops trailing zeros (`"1 KiB"`, `"1.5 MiB"`); `number` without
   `decimals` keeps the number's own digits.
6. `table`: columns left-aligned unless `align` says otherwise; with no
   border they are separated by two spaces, a header is underlined with
   `-`, and lines lose their trailing spaces.
