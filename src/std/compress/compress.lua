-- @std.compress: gzip, zlib, deflate, brotli and zstd, in one call or a
-- piece at a time, with a limit on what decompression produces
-- (docs/specs/std-compress.md). A mixed module: this file is the API; the
-- streams are in the native core (src/std/compress/native.c,
-- @std.compress.native) over zlib, brotli and zstd.
local core = require("@std.compress.native")

---@class std.compress
local compress = {}

---The versions of the libraries: `{zlib, brotli, zstd}`.
---
---```lua
---print(compress.versions().zstd)   --> "1.5.7"
---```
---@return {zlib: string, brotli: string, zstd: string}
function compress.versions()
    return core.versions()
end

return compress
