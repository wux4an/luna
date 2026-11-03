-- Compresses and decompresses data as gzip (RFC 1952): the format of `.gz`
-- files and of HTTP's `gzip` content encoding.
--
-- Members one after another decompress as one, as `gzip -d` reads them. The
-- header carries no name or time, so the same data gives the same bytes. A
-- damaged input is `invalid`, because gzip has a checksum. `level` defaults to
-- 6, from 0 to 9.
--
-- # Examples
--
-- ```lua
-- local gzip = require("@std.compress.gzip")
-- local packed = gzip.compress("hello")
-- gzip.decompress(packed) --> "hello"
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
-- the library is the zlib part of the native core (internals/specs/std-compress.md).
local compress = require("@std.compress")
local core = require("@std.compress.native.zlib")

---Compresses and decompresses data as gzip (RFC 1952).
---@class std.compress.gzip: std.compress.format
local gzip = compress._format("gzip", function(compressing, level) return core.stream("gzip", compressing, level) end,
  core.version)
return gzip
