-- @std.compress.zlib: zlib (RFC 1950) over zlib (docs/specs/std-compress.md).
local compress = require("@std.compress")
local core = require("@std.compress.native.zlib")

---zlib: deflate with a small header and an Adler-32 checksum (HTTP calls
---it "deflate").
---
---```lua
---local zlib = require("@std.compress.zlib")
---local back = assert(zlib.decompress(zlib.compress(data)))
---```
---@class std.compress.zlib: std.compress.format
local zlib = compress._format("zlib", function(compressing, level) return core.stream("zlib", compressing, level) end,
                              core.version)
return zlib
