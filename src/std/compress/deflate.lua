-- Compresses and decompresses raw deflate (RFC 1951): no header and no
-- checksum, as the entries of a zip archive hold it.
--
-- Damaged data may decompress to other bytes without an error. Use
-- [`@std.compress.gzip`] or [`@std.compress.zlib`] to find damage. `level`
-- defaults to 6, from 0 to 9.
--
-- # Examples
--
-- ```lua
-- local deflate = require("@std.compress.deflate")
-- local packed = deflate.compress("hello")
-- deflate.decompress(packed) --> "hello"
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

---Compresses and decompresses raw deflate (RFC 1951), without a checksum.
---@class std.compress.deflate: std.compress.format
local deflate = compress._format("deflate",
  function(compressing, level) return core.stream("deflate", compressing, level) end,
  core.version)
return deflate
