---@meta
-- @std.toml: TOML 1.1 decoding with tomlc17 (src/std/toml/native.c,
-- docs/specs/std-toml.md).

---@class std.toml
local toml = {}

--- Metatable of every decoded array, so an empty array (`[]`) can be told
--- apart from an empty table (`{}`).
---
--- ```lua
--- local v = toml.decode("a = []")
--- assert(getmetatable(v.a) == toml.array)
--- ```
---@type table
toml.array = {}

--- Decodes a TOML document. Tables and inline tables become tables, arrays
--- become tables marked with `toml.array`, integers and floats become
--- numbers (integers beyond ±2^53 are an error), and dates and times become
--- RFC 3339 strings. Invalid documents return `nil`, a message with the
--- line and the code `"invalid"`.
---
--- ```lua
--- local config, err = toml.decode('[package]\nname = "hello"\n')
--- if not config then error(err) end  -- toml.decode: line 2: ...
--- print(config.package.name)
--- ```
---@param text string
---@return table? value
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function toml.decode(text) end

return toml
