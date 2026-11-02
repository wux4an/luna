-- @std.compress.zstd: Zstandard (RFC 8878) (internals/specs/std-compress.md).
local compress = require("@std.compress")
local core = require("@std.compress.native.zstd")

---Zstandard, with a content checksum (frames made elsewhere without one
---cannot detect damage): frames one after another decompress as one; a
---frame that needs a window past 128 MiB is refused, but each
---decompressor may reserve up to that (virtual) memory. Levels past 19
---compress better and need much more memory in a compressor (about 800
---MiB at 22).
---
---```lua
---local zstd = require("@std.compress.zstd")
---local packed = zstd.compress(data, {level = 19})
---```
---@class std.compress.zstd: std.compress.format
local zstd = compress._format("zstd", core.stream, core.version)
return zstd
