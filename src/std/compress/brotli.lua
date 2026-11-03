-- Compresses and decompresses data as brotli (RFC 7932), the web's `br`
-- content encoding, in one call or a piece at a time.
--
-- Brotli has no checksum: damaged data may decompress to other bytes without
-- an error. Use [`@std.compress.gzip`] or [`@std.compress.zstd`] to find
-- damage. `level` defaults to 6, from 0 to 11.
--
-- # Examples
--
-- ```lua
-- local brotli = require("@std.compress.brotli")
-- local packed = brotli.compress("page", {level = 11})
-- brotli.decompress(packed) --> "page"
-- ```
--
-- # Topics
--
-- ## One call
-- - [`compress`]
-- - [`decompress`]
--
-- ## Streams
-- - [`compressor`]
-- - [`decompressor`]
--
-- ## Version
-- - [`version`]

-- The functions are `@std.compress`'s format table (src/std/compress/compress.lua);
-- the library is the brotli part of the native core (internals/specs/std-compress.md).
local compress = require("@std.compress")
local core = require("@std.compress.native.brotli")

---Compresses and decompresses data as brotli (RFC 7932).
---@class std.compress.brotli: std.compress.format
local brotli = compress._format("brotli", core.stream, core.version)
return brotli
