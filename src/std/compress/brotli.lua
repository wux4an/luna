-- @std.compress.brotli: brotli (RFC 7932) (internals/specs/std-compress.md).
local compress = require("@std.compress")
local core = require("@std.compress.native.brotli")

---brotli, the web's "br". It has no checksum: damaged data may decompress
---to other bytes without an error.
---
---```lua
---local brotli = require("@std.compress.brotli")
---local packed = brotli.compress(page, {level = 11})
---```
---@class std.compress.brotli: std.compress.format
local brotli = compress._format("brotli", core.stream, core.version)
return brotli
