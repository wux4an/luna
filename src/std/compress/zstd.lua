-- Compresses and decompresses data as Zstandard (RFC 8878), with a content
-- checksum: damage is found in the frames luna makes.
--
-- Frames one after another decompress as one. A frame that needs a window past
-- 128 MiB is refused, though each decompressor may reserve up to that much
-- (virtual) memory. `level` defaults to 3, from 1 to 22. Levels past 19
-- compress better but need much more memory: about 800 MiB at 22.
--
-- # Examples
--
-- ```lua
-- local zstd = require("@std.compress.zstd")
-- local packed = zstd.compress("hello", {level = 19})
-- zstd.decompress(packed) --> "hello"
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
-- the library is the zstd part of the native core (internals/specs/std-compress.md).
local compress = require("@std.compress")
local core = require("@std.compress.native.zstd")

---Compresses and decompresses data as Zstandard (RFC 8878).
---@class std.compress.zstd: std.compress.format
local zstd = compress._format("zstd", core.stream, core.version)
return zstd
