# Spec: `@std.encoding`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-1-data.md`](../../tasks/archive/std-maps/std-1-data.md)
(id `std-encoding`).

## Objective

Every common binary-to-text encoding in one module, strict on decoding
(malformed input is an error with its position, never silently skipped).

## API

```lua
local encoding = require("@std.encoding")

encoding.base64.encode("luna")               --> "bHVuYQ=="
encoding.base64.encode("luna", {url = true, padding = false})  --> "bHVuYQ"
encoding.hex.decode("6c756e61")              --> "luna"
encoding.percent.encode("a b&c")             --> "a%20b%26c"
local n, next_pos = encoding.varint.decode("\xac\x02")  --> 300, 3
```

Each family is a table with `encode(data, opts?)` and `decode(text, opts?)`;
`decode` returns the bytes, or `nil, message, "invalid"` naming the
position of the first bad character.

| Family | Variants and options |
|---|---|
| `hex` | `upper` on encode; decode accepts both cases |
| `base64` | RFC 4648: `url` (URL-safe alphabet), `padding` (default true on encode; decode accepts with or without, rejects wrong padding), `wrap` (line length, e.g. 76 for MIME; decode ignores line breaks only when `wrap` or `mime` is set) |
| `base32` | RFC 4648 standard and `hex` alphabet, `padding`; decode case-insensitive |
| `base58` | Bitcoin alphabet; leading zero bytes as `1`s |
| `ascii85` | Adobe's variant, `z` for four zero bytes, optional `<~ ~>` delimiters (`delimiters = true`) |
| `varint` | Unsigned LEB128 (protobuf): `encode(n)`, `decode(s, pos?)` → value and next position; `zigzag = true` for signed; values beyond 2^53 come and go as int64 |
| `quoted_printable` | RFC 2045, 76-column soft line breaks, `binary` mode (encode CR/LF too) |
| `percent` | RFC 3986: `encode(s, {safe = "/"})` (unreserved plus `safe` kept), `form = true` for `application/x-www-form-urlencoded` (`+` for space); decode rejects truncated `%` escapes |

## Behavior

- Inputs are byte strings; any byte may be encoded.
- Decoders are strict: an invalid character, a bad length, wrong padding,
  or non-zero trailing bits (base64/base32) are `invalid`, with the
  position.
- Non-string arguments and unknown options raise.

## Technical design

Native module (`native.c` + `---@meta` stub): table-driven encoders and
decoders in C, linear time.

## Testing strategy

`tests/std/encoding_test.lua`: RFC 4648's test vectors (base64, base32,
base32hex, base16), Bitcoin's base58 vectors, Adobe ascii85 examples,
protobuf varint examples (300 → `ac 02`) and zigzag, RFC 2045 examples,
RFC 3986 percent cases; every kind of malformed input with its position;
round trips of random bytes (0–1024 bytes). Runs as a binary on the three
targets.

## Success criteria

1. Every published test vector passes; every malformed input is an
   error with the position.
2. `decode(encode(x)) == x` for random data in every family.

## Decisions

1. One `encoding` module with families as fields (from the decision form).
2. Strict decoding by default; no lenient mode in this round.
3. A mixed module (the `.lua` requires `@std.int64` and re-exports the
   native core's families) so that `luna build` links int64, which varint
   returns beyond 2^53.
4. base64 `wrap` uses `newline` (default `"\n"`, as PEM and Python;
   `"\r\n"` for strict MIME). `decode` skips CR/LF only with `wrap` or
   `mime`.
5. `varint.decode(s, pos?, opts?)`: `opts` may take the place of `pos`.
   The position in an error is where the varint starts. Non-minimal
   encodings are accepted, as protobuf does.
6. Quoted-printable keeps hard line breaks as they are (`\n` or `\r\n`)
   so that text round-trips; soft breaks are `=\r\n`. `decode` accepts
   lowercase hex escapes and drops whitespace only where RFC 2045 calls it
   transport padding: at the end of a line and between `=` and a soft
   break.
7. ascii85 `decode` ignores whitespace (Adobe's rule) and rejects a final
   group of one character and groups above 2^32 - 1.
8. Arguments must be strings: numbers are not converted, so a
   programming mistake is not encoded silently.
