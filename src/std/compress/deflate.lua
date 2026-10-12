-- @std.compress.deflate: raw deflate (RFC 1951) over zlib
-- (docs/specs/std-compress.md).
local compress = require("@std.compress")
local core = require("@std.compress.native.zlib")

---Raw deflate, without a header or a checksum (what zip entries hold):
---damaged data may decompress to other bytes without an error. Use gzip or
---zlib to detect damage.
---
---```lua
---local deflate = require("@std.compress.deflate")
---local back = assert(deflate.decompress(deflate.compress(data)))
---```
---@class std.compress.deflate: std.compress.format
local deflate = compress._format("deflate",
                                 function(compressing, level) return core.stream("deflate", compressing, level) end,
                                 core.version)
return deflate
