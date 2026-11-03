-- Compresses and decompresses data as zlib (RFC 1950): deflate with a small
-- header and an Adler-32 checksum. HTTP calls it `deflate`.
--
-- Damaged input is `invalid`: its header or its checksum does not match.
-- `level` defaults to 6, from 0 to 9.
--
-- # Examples
--
-- ```lua
-- local zlib = require("@std.compress.zlib")
-- local packed = zlib.compress("hello")
-- zlib.decompress(packed) --> "hello"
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

---Compresses and decompresses data as zlib (RFC 1950).
---@class std.compress.zlib: std.compress.format
local zlib = compress._format("zlib", function(compressing, level) return core.stream("zlib", compressing, level) end,
  core.version)
return zlib
