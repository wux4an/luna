-- @std.encoding: binary-to-text encodings (internals/specs/std-encoding.md).
-- A mixed module: the encoders and decoders are in the native core
-- (src/std/encoding/native.c, @std.encoding.native); this file is the
-- annotated API.
--
-- Each family has `encode(data, opts?)` and `decode(text, opts?)`. Decoders
-- are strict: malformed input returns `nil, message, "invalid"` with the
-- position of the first bad byte. Wrong argument types and unknown options
-- raise.
require("@std.int64") -- varint returns int64 beyond 2^53: link it in binaries
local core = require("@std.encoding.native")

---@class std.encoding.family
---@field encode fun(data: string, opts?: table): string
---@field decode fun(text: string, opts?: table): string?, string?, string?

---@class std.encoding.hex
---@field encode fun(data: string, opts?: {upper?: boolean}): string
---@field decode fun(text: string): string?, string?, string?

---@class std.encoding.base64
---@field encode fun(data: string, opts?: {url?: boolean, padding?: boolean, wrap?: integer, newline?: string}): string
---@field decode fun(text: string, opts?: {url?: boolean, wrap?: integer|boolean, mime?: boolean}): string?, string?, string?

---@class std.encoding.base32
---@field encode fun(data: string, opts?: {hex?: boolean, padding?: boolean}): string
---@field decode fun(text: string, opts?: {hex?: boolean}): string?, string?, string?

---@class std.encoding.ascii85
---@field encode fun(data: string, opts?: {delimiters?: boolean}): string
---@field decode fun(text: string, opts?: {delimiters?: boolean}): string?, string?, string?

---@class std.encoding.varint
---@field encode fun(n: integer|std.int64.value, opts?: {zigzag?: boolean}): string
---@field decode fun(s: string, pos?: integer|{zigzag?: boolean}, opts?: {zigzag?: boolean}): (integer|std.int64.value)?, (integer|string)?, string?

---@class std.encoding.quoted_printable
---@field encode fun(data: string, opts?: {binary?: boolean}): string
---@field decode fun(text: string): string?, string?, string?

---@class std.encoding.percent
---@field encode fun(data: string, opts?: {safe?: string, form?: boolean}): string
---@field decode fun(text: string, opts?: {form?: boolean}): string?, string?, string?

---@class std.encoding
local encoding = {}

--- Hexadecimal (base16). `encode` options: `upper`. `decode` accepts both
--- cases.
---
--- ```lua
--- encoding.hex.encode("luna")        --> "6c756e61"
--- encoding.hex.decode("6C756E61")    --> "luna"
--- ```
---@type std.encoding.hex
encoding.hex = core.hex

--- Base64 (RFC 4648). Options: `url` (URL-safe alphabet), `padding`
--- (encode; default true), `wrap` (encode: line length, e.g. 76 for MIME or
--- 64 for PEM; decode: skip line breaks), `newline` (encode; default "\n"),
--- `mime` (decode: skip line breaks). `decode` accepts input with or without
--- padding and rejects wrong padding and non-zero trailing bits.
---
--- ```lua
--- encoding.base64.encode("luna")                                --> "bHVuYQ=="
--- encoding.base64.encode("luna", {url = true, padding = false})  --> "bHVuYQ"
--- ```
---@type std.encoding.base64
encoding.base64 = core.base64

--- Base32 (RFC 4648). Options: `hex` (the base32hex alphabet), `padding`
--- (encode; default true). `decode` is case-insensitive.
---
--- ```lua
--- encoding.base32.encode("foo")  --> "MZXW6==="
--- ```
---@type std.encoding.base32
encoding.base32 = core.base32

--- Base58 with Bitcoin's alphabet; leading zero bytes are `1`s.
---
--- ```lua
--- encoding.base58.encode("\0\1")  --> "12"
--- ```
---@type std.encoding.family
encoding.base58 = core.base58

--- Ascii85, Adobe's variant: `z` for four zero bytes; `delimiters = true`
--- writes (encode) or requires (decode) `<~ ~>`. `decode` ignores
--- whitespace.
---
--- ```lua
--- encoding.ascii85.encode("hello world")  --> "BOu!rD]j7BEbo7"
--- ```
---@type std.encoding.ascii85
encoding.ascii85 = core.ascii85

--- Varints: unsigned LEB128, as in protobuf. `encode(n, opts?)` takes an
--- integer number within ±2^53 or an int64; `decode(s, pos?, opts?)`
--- returns the value and the next position (values beyond 2^53 are int64).
--- `zigzag = true` encodes signed values.
---
--- ```lua
--- encoding.varint.encode(300)                       --> "\172\2"
--- encoding.varint.decode("\172\2")                  --> 300, 3
--- encoding.varint.encode(-1, {zigzag = true})       --> "\1"
--- ```
---@type std.encoding.varint
encoding.varint = core.varint

--- Quoted-printable (RFC 2045): lines of at most 76 columns with soft
--- breaks (`=\r\n`); line breaks are kept unless `binary = true`, which
--- encodes CR and LF too. `decode` removes trailing whitespace of lines.
---
--- ```lua
--- encoding.quoted_printable.encode("café")  --> "caf=C3=A9"
--- ```
---@type std.encoding.quoted_printable
encoding.quoted_printable = core.quoted_printable

--- Percent-encoding (RFC 3986): unreserved characters and those in `safe`
--- are kept. `form = true` is `application/x-www-form-urlencoded` (`+` for
--- space). `decode` rejects truncated or invalid `%` escapes.
---
--- ```lua
--- encoding.percent.encode("a b&c")                      --> "a%20b%26c"
--- encoding.percent.encode("/a b", {safe = "/"})         --> "/a%20b"
--- encoding.percent.decode("a+b", {form = true})         --> "a b"
--- ```
---@type std.encoding.percent
encoding.percent = core.percent

return encoding
