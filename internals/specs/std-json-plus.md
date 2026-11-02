# Spec: `@std.json` additions (round 2)

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-json-plus`). Extends [`std-json.md`](std-json.md).

## Objective

Read the JSON people meet beyond strict RFC 8259 documents: configuration
with comments (JSONC: `tsconfig.json`, VS Code settings), log and data
streams in JSON Lines, and integers that do not fit a double (IDs,
timestamps in nanoseconds) — exactly.

## API

```lua
local json = require("@std.json")

local config = assert(json.decode(tsconfig, {comments = true}))   -- JSONC
local event = assert(json.decode('{"id": 9007199254740993}'))
print(event.id)                       --> 9007199254740993 (an int64)

for record, err in json.lines(assert(fs.open("events.jsonl"))) do
    if err then error(err) end
    print(record.type)
end
print(json.encode_lines({{a = 1}, {a = 2}}))   --> '{"a":1}\n{"a":2}\n'
```

| Addition | Result |
|---|---|
| `json.decode(text, opts)` | `opts.comments`: `//` and `/* */` comments and trailing commas (JSONC); `opts.int64` (default true): integers beyond ±2^53 decode as `@std.int64` values, exact; `false` gives doubles |
| `json.lines(source, opts?)` | Iterator over the values of JSON Lines (a string, a line iterator such as `fs.lines(path)`, an open `@std.fs` file or any object with `read("*l")`); each line one value, blank lines skipped; errors are yielded as `false, message, "invalid"` items naming the line |
| `json.encode_lines(list, opts?)` | One compact value per line, each followed by `\n` |

## Behavior

- Without options, `decode` accepts exactly RFC 8259 JSON, as before.
- Errors keep `line L, column C` (now exact for every error, comments
  included).
- Integers are decoded exactly: within ±2^53 as numbers, beyond as int64
  (`opts.int64 = false`: rounded doubles, the previous behavior). Numbers
  with a fraction or exponent are doubles.
- `encode` already writes int64 exactly (round 1).

## Technical design

The decoder becomes luna's own (C, in `src/std/json/`): cJSON keeps no
text for numbers, so it cannot tell `9007199254740993` from
`9007199254740992`, and comments need a lexer anyway. It is a single-pass
recursive-descent parser producing Lua values directly, with a depth
limit and the same values and errors as before (the existing tests stay).
cJSON remains the encoder.

## Testing strategy

`tests/std/json_test.lua` grows: the JSONTestSuite `y_`/`n_` cases
(accept/reject, adapted), JSONC comments and trailing commas in every
position, comments rejected without the option, int64 boundaries (±2^53,
±2^53 + 1, ±2^63 − 1, beyond int64 → double or error as specified), JSON
Lines from strings and files with errors on given lines. Runs as a binary
on the three targets.

## Success criteria

1. JSONTestSuite: every `y_` case accepted, every `n_` case rejected.
2. Every integer of the int64 range round-trips exactly through
   `decode` and `encode`.

## Decisions

1. JSON5 is not included (the map listed it): its grammar is much larger
   than JSONC's and rare outside a few configuration files; JSONC covers
   the common ones.
2. No streaming decoder for a single huge document (the map listed it):
   JSON Lines covers streams of records, and a single multi-gigabyte
   document is better read with a dedicated format.
3. Integers beyond 2^53 become int64 by default: exact is the safe
   default; a number above the int64 range stays a double.
4. luna's own decoder replaces cJSON's for decoding (exact integers,
   comments, exact positions); cJSON keeps encoding.
5. `@std.json` became a mixed module: `json.lua` (the API, `lines`,
   `encode_lines`) over the core `@std.json.native` (decoder, cJSON's
   encoder, `array`, `null`). A binary that uses it links its core and
   `@std.int64`.
6. `json.lines` yields a bad line as `false, message, "invalid"` (as
   `csv.rows`), not `nil, message`: `nil` would end the `for` loop. As
   `false` is also a JSON value, the error is told by the second value.
   The message is `json.lines: line N, column C: …`.
7. Strings must be valid UTF-8 (an invalid byte is `unexpected byte
   0x…`); a lone surrogate escape (`\ud800`) becomes U+FFFD; duplicate
   keys keep the last value; nesting deeper than 1000 levels is
   `invalid`. A byte order mark is not accepted (RFC 8259 forbids
   adding one; JSONTestSuite leaves it to implementations).
8. JSONC's trailing comma is allowed once, before `]` or `}`: `[1,,]`
   and `[,]` stay errors.
9. JSONTestSuite at commit `1ef36fa` (in `build/testdata/`): every `y_`
   case (95) is accepted and every `n_` case (188) rejected; the `i_`
   cases (implementation-defined) are decoded only to prove they never
   crash.
