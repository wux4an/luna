-- @std.compress.gzip: gzip (RFC 1952) over zlib (docs/specs/std-compress.md).
local compress = require("@std.compress")
local core = require("@std.compress.native.zlib")

---gzip: members one after another decompress as one, as `gzip -d` reads
---them; the header carries no name or time.
---
---```lua
---local gzip = require("@std.compress.gzip")
---local packed = gzip.compress(data)
---local back = assert(gzip.decompress(packed))
---```
---@class std.compress.gzip: std.compress.format
local gzip = compress._format("gzip", function(compressing, level) return core.stream("gzip", compressing, level) end,
                              core.version)
return gzip
