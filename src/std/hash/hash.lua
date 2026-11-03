-- Fast non-cryptographic hashes and checksums, for tables, sharding and caches.
-- Cryptographic hashes are in [`@std.crypto`].
--
-- Every function takes the data, an optional seed and optional options:
-- `hash.xxh3(data, seed?, opts?)`. The options may take the place of the seed. A
-- 32-bit result is a number, and a 64-bit result is an unsigned integer of
-- [`@std.int64`]. `opts.hex = true` returns lowercase hex instead: 8 digits for 32
-- bits, 16 digits for 64 bits. The data must be a string.
--
-- Each function has a stream version, `hash.<name>_stream(seed?)`, for data that
-- comes in pieces: its `update(data)` adds data, and its `digest(opts?)` returns the
-- digest of the data so far, so more data may follow.
--
-- # Examples
--
-- ```lua
-- local hash = require("@std.hash")
-- hash.crc32("123456789") --> 0xcbf43926
-- hash.crc32("123456789", {hex = true}) --> "cbf43926"
-- local h = hash.crc32_stream()
-- h:update("lu"):update("na")
-- h:digest({hex = true}) --> "c3452afb"
-- ```
--
-- # Topics
--
-- ## Checksums
-- - [`crc32`]
-- - [`crc32c`]
-- - [`crc64`]
-- - [`adler32`]
--
-- ## Fast hashes
-- - [`fnv1a32`]
-- - [`fnv1a64`]
-- - [`murmur3`]
-- - [`xxh32`]
-- - [`xxh64`]
-- - [`xxh3`]
--
-- ## Streams
-- - [`crc32_stream`]
-- - [`crc32c_stream`]
-- - [`crc64_stream`]
-- - [`adler32_stream`]
-- - [`fnv1a32_stream`]
-- - [`fnv1a64_stream`]
-- - [`murmur3_stream`]
-- - [`xxh32_stream`]
-- - [`xxh64_stream`]
-- - [`xxh3_stream`]
--
-- ## Types
-- - [`std.hash.stream`]
-- - [`std.hash.seed`]
-- - [`std.hash.opts`]

-- (Developer note: the algorithms are in the native core (src/std/hash/native.c,
-- @std.hash.native), with xxHash from scripts/deps.lock. The spec is
-- internals/specs/std-hash.md.)
require("@std.int64") -- the core returns int64 values: link it in binaries
local core = require("@std.hash.native")

--- A seed: a number, or an unsigned 64-bit value. A seed that is out of the width of the algorithm raises.
---
--- ```lua
--- hash.xxh3("luna", 1, {hex = true}) ~= hash.xxh3("luna", {hex = true}) --> true
--- ```
---@alias std.hash.seed integer|std.int64.value
--- The options of a hash. `hex` (default `false`) returns lowercase hex instead of a number or an unsigned integer.
---
--- ```lua
--- hash.adler32("Wikipedia", {hex = true}) --> "11e60398"
--- ```
---@alias std.hash.opts {hex?: boolean}

--- A hash that takes its data in pieces: a stream from one of the `_stream` functions.
---
--- `update` returns the stream itself, so calls chain. `digest` may be called again after more data.
---
--- # Examples
---
--- ```lua
--- local h = hash.crc32_stream()
--- h:update("lu") == h --> true
--- h:update("na"):digest({hex = true}) --> "c3452afb"
--- ```
---@class std.hash.stream
--- Adds `data` to the stream, and returns the stream, so calls can be chained.
---
--- # Examples
---
--- ```lua
--- local h = hash.crc32_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "c3452afb"
--- ```
---@field update fun(self: std.hash.stream, data: string): std.hash.stream adds `data`, and returns the stream
--- Returns the digest of all the data added so far; the stream stays open.
---
--- With `hex`, the digest is lowercase hex. More data can be added after a digest.
---
--- # Examples
---
--- ```lua
--- local h = hash.crc32_stream()
--- h:update("lu")
--- h:digest({hex = true}) --> "a8feb3e7"
--- h:update("na"):digest({hex = true}) --> "c3452afb"
--- ```
---@field digest fun(self: std.hash.stream, opts?: std.hash.opts): integer|std.int64.value|string the digest of the data so far

---@class std.hash
local hash = {}

--- Returns the CRC-32 of `data`, as zlib and gzip compute it: a 32-bit number.
---
--- `seed` is a CRC to continue from. A CRC over pieces equals the CRC of the whole, so
--- `crc32("na", crc32("lu"))` is the CRC of `"luna"`.
---
--- # Examples
---
--- ```lua
--- hash.crc32("123456789") --> 0xcbf43926
--- hash.crc32("123456789", {hex = true}) --> "cbf43926"
--- ```
---
--- Continuing from the CRC of the first piece:
---
--- ```lua
--- hash.crc32("na", hash.crc32("lu")) --> 0xc3452afb
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.crc32 = core.crc32

--- Returns the CRC-32C of `data`: a 32-bit number.
---
--- It uses the Castagnoli polynomial, which iSCSI and ext4 use.
---
--- `seed` continues a CRC, as in [`crc32`].
---
--- # Examples
---
--- ```lua
--- hash.crc32c("123456789") --> 0xe3069283
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.crc32c = core.crc32c

--- Returns the CRC-64/XZ of `data`, as the xz format computes it: an unsigned 64-bit value. It takes no seed.
---
--- # Examples
---
--- ```lua
--- hash.crc64("123456789", {hex = true}) --> "995dc9bbdf1939fa"
--- ```
---
--- # Raises
---
--- Raises if a seed is given.
---
--- ```lua should-raise
--- hash.crc64("123456789", 1)
--- ```
---@type fun(data: string, opts?: std.hash.opts): std.int64.value|string
hash.crc64 = core.crc64

--- Returns the Adler-32 of `data`, as zlib computes it: a 32-bit number.
---
--- `seed` continues from a previous value, and defaults to 1.
---
--- # Examples
---
--- ```lua
--- hash.adler32("Wikipedia") --> 0x11e60398
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.adler32 = core.adler32

--- Returns the FNV-1a hash of `data`, 32 bits. It takes no seed.
---
--- # Examples
---
--- ```lua
--- hash.fnv1a32("a") --> 0xe40c292c
--- ```
---@type fun(data: string, opts?: std.hash.opts): integer|string
hash.fnv1a32 = core.fnv1a32

--- Returns the FNV-1a hash of `data`, 64 bits: an unsigned 64-bit value. It takes no seed.
---
--- # Examples
---
--- ```lua
--- hash.fnv1a64("luna", {hex = true}) --> "b1ba25adf2988067"
--- ```
---@type fun(data: string, opts?: std.hash.opts): std.int64.value|string
hash.fnv1a64 = core.fnv1a64

--- Returns the MurmurHash3 x86 hash of `data`: a 32-bit number.
---
--- # Examples
---
--- ```lua
--- hash.murmur3("Hello, world!", 1234) --> 0xfaf6cdb3
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.murmur3 = core.murmur3

--- Returns the XXH32 hash of `data`: a 32-bit number.
---
--- # Examples
---
--- ```lua
--- hash.xxh32("luna", {hex = true}) --> "c94dd1b0"
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.xxh32 = core.xxh32

--- Returns the XXH64 hash of `data`: an unsigned 64-bit value.
---
--- # Examples
---
--- ```lua
--- hash.xxh64("luna", {hex = true}) --> "2ee51b78df941b87"
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): std.int64.value|string
hash.xxh64 = core.xxh64

--- Returns the XXH3 64-bit hash of `data`: an unsigned 64-bit value.
---
--- It suits hash tables, caches and content addresses.
---
--- # Examples
---
--- ```lua
--- hash.xxh3("luna", {hex = true}) --> "44e63238c45bb653"
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): std.int64.value|string
hash.xxh3 = core.xxh3

--- Returns a stream of [`crc32`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the CRC of the data so far.
---
--- `digest` does not end the stream, so more data may follow. `seed` is as in [`crc32`].
---
--- # Examples
---
--- ```lua
--- local h = hash.crc32_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "c3452afb"
--- ```
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.crc32_stream = core.crc32_stream
--- Returns a stream of [`crc32c`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the CRC of the data so far.
---
--- # Examples
---
--- ```lua
--- local h = hash.crc32c_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "3374c570"
--- ```
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.crc32c_stream = core.crc32c_stream
--- Returns a stream of [`crc64`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the CRC of the data so far. It takes no seed.
---
--- # Examples
---
--- ```lua
--- local h = hash.crc64_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "9cc9b7a1002f293a"
--- ```
---@type fun(): std.hash.stream
hash.crc64_stream = core.crc64_stream
--- Returns a stream of [`adler32`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the checksum of the data so far.
---
--- # Examples
---
--- ```lua
--- local h = hash.adler32_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "045001b1"
--- ```
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.adler32_stream = core.adler32_stream
--- Returns a stream of [`fnv1a32`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the hash of the data so far. It takes no seed.
---
--- # Examples
---
--- ```lua
--- local h = hash.fnv1a32_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "05033d87"
--- ```
---@type fun(): std.hash.stream
hash.fnv1a32_stream = core.fnv1a32_stream
--- Returns a stream of [`fnv1a64`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the hash of the data so far. It takes no seed.
---
--- # Examples
---
--- ```lua
--- local h = hash.fnv1a64_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "b1ba25adf2988067"
--- ```
---@type fun(): std.hash.stream
hash.fnv1a64_stream = core.fnv1a64_stream
--- Returns a stream of [`murmur3`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the hash of the data so far.
---
--- # Examples
---
--- ```lua
--- local h = hash.murmur3_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "828aa27c"
--- ```
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.murmur3_stream = core.murmur3_stream
--- Returns a stream of [`xxh32`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the hash of the data so far.
---
--- # Examples
---
--- ```lua
--- local h = hash.xxh32_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "c94dd1b0"
--- ```
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.xxh32_stream = core.xxh32_stream
--- Returns a stream of [`xxh64`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the hash of the data so far.
---
--- # Examples
---
--- ```lua
--- local h = hash.xxh64_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "2ee51b78df941b87"
--- ```
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.xxh64_stream = core.xxh64_stream
--- Returns a stream of [`xxh3`], for data in pieces.
--- `update(data)` adds data, and `digest(opts?)` returns the hash of the data so far.
---
--- # Examples
---
--- ```lua
--- local h = hash.xxh3_stream()
--- h:update("lu"):update("na")
--- h:digest({hex = true}) --> "44e63238c45bb653"
--- ```
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.xxh3_stream = core.xxh3_stream

return hash
