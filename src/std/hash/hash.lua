-- @std.hash: fast non-cryptographic hashes and checksums
-- (internals/specs/std-hash.md); cryptographic ones are in @std.crypto. A mixed
-- module: the algorithms are in the native core (src/std/hash/native.c,
-- @std.hash.native, xxHash from scripts/deps.lock).
--
-- Every function is `hash.<name>(data, seed?, opts?)` (`opts` may take the
-- place of `seed`): 32-bit results are numbers and 64-bit ones unsigned
-- `@std.int64` values; `opts.hex = true` returns lowercase hex (8 or 16
-- digits). `hash.<name>_stream(seed?)` hashes data in pieces: `update(data)`
-- (chainable) and `digest(opts?)`, which can be called again after more
-- updates.
require("@std.int64") -- the core returns int64 values: link it in binaries
local core = require("@std.hash.native")

---@alias std.hash.seed integer|std.int64.value
---@alias std.hash.opts {hex?: boolean}

---@class std.hash.stream
---@field update fun(self: std.hash.stream, data: string): std.hash.stream
---@field digest fun(self: std.hash.stream, opts?: std.hash.opts): integer|std.int64.value|string

---@class std.hash
local hash = {}

--- CRC-32 (IEEE 802.3, as zlib and gzip). `seed` is a previous CRC to
--- continue: `crc32("na", crc32("lu")) == crc32("luna")`.
---
--- ```lua
--- hash.crc32("123456789")                --> 0xcbf43926
--- hash.crc32("123456789", {hex = true})  --> "cbf43926"
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.crc32 = core.crc32

--- CRC-32C (Castagnoli, as iSCSI, ext4 and SCTP); `seed` continues a CRC.
---
--- ```lua
--- hash.crc32c("123456789")  --> 0xe3069283
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.crc32c = core.crc32c

--- CRC-64/XZ (as xz), an unsigned int64.
---
--- ```lua
--- hash.crc64("123456789", {hex = true})  --> "995dc9bbdf1939fa"
--- ```
---@type fun(data: string, opts?: std.hash.opts): std.int64.value|string
hash.crc64 = core.crc64

--- Adler-32 (zlib); `seed` continues a previous value (default 1).
---
--- ```lua
--- hash.adler32("Wikipedia")  --> 0x11e60398
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.adler32 = core.adler32

--- FNV-1a, 32 bits.
---
--- ```lua
--- hash.fnv1a32("a")  --> 0xe40c292c
--- ```
---@type fun(data: string, opts?: std.hash.opts): integer|string
hash.fnv1a32 = core.fnv1a32

--- FNV-1a, 64 bits (an unsigned int64).
---@type fun(data: string, opts?: std.hash.opts): std.int64.value|string
hash.fnv1a64 = core.fnv1a64

--- MurmurHash3 x86_32.
---
--- ```lua
--- hash.murmur3("Hello, world!", 1234)  --> 0xfaf6cdb3
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.murmur3 = core.murmur3

--- XXH32.
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): integer|string
hash.xxh32 = core.xxh32

--- XXH64 (an unsigned int64).
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): std.int64.value|string
hash.xxh64 = core.xxh64

--- XXH3, 64 bits (an unsigned int64): the fastest here, for hash tables,
--- caches and content addressing.
---
--- ```lua
--- hash.xxh3("luna", {hex = true})  --> 16 hex digits
--- ```
---@type fun(data: string, seed?: std.hash.seed|std.hash.opts, opts?: std.hash.opts): std.int64.value|string
hash.xxh3 = core.xxh3

--- Streams: `hash.crc32_stream(seed?)`, `crc32c_stream`, `crc64_stream`,
--- `adler32_stream`, `fnv1a32_stream`, `fnv1a64_stream`, `murmur3_stream`,
--- `xxh32_stream`, `xxh64_stream`, `xxh3_stream`.
---
--- ```lua
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- local h = hash.crc32_stream()
--- for chunk in chunks do h:update(chunk) end
--- print(h:digest({hex = true}))
--- ```
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.crc32_stream = core.crc32_stream
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.crc32c_stream = core.crc32c_stream
---@type fun(): std.hash.stream
hash.crc64_stream = core.crc64_stream
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.adler32_stream = core.adler32_stream
---@type fun(): std.hash.stream
hash.fnv1a32_stream = core.fnv1a32_stream
---@type fun(): std.hash.stream
hash.fnv1a64_stream = core.fnv1a64_stream
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.murmur3_stream = core.murmur3_stream
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.xxh32_stream = core.xxh32_stream
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.xxh64_stream = core.xxh64_stream
---@type fun(seed?: std.hash.seed): std.hash.stream
hash.xxh3_stream = core.xxh3_stream

return hash
