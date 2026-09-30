---@meta
-- @std.json: JSON with cJSON (src/std/json/native.c, docs/specs/std-json.md).

---@class std.json
local json = {}

--- Sentinel for JSON's `null`: `decode` returns it for each `null` and
--- `encode` writes it as `null`. That way a `null` keeps its place in
--- arrays and objects (a `nil` would erase it).
---
--- ```lua
--- local value = json.decode("[1,null]")
--- assert(value[2] == json.null)
--- ```
---@type userdata
json.null = nil

--- Encodes a Lua value as JSON.
---
--- A table is an array if it is marked with `json.array` or if its keys
--- are exactly `1..n`; otherwise it is an object (numeric keys are written
--- as strings). An empty unmarked table is `{}`. Raises an error, with the
--- value's path, on cycles, NaN/infinity, functions, userdata or keys
--- that are neither strings nor numbers.
---
--- ```lua
--- json.encode({name = "luna", tags = json.array()})  --> {"name":"luna","tags":[]}
--- json.encode({a = {1}}, {pretty = true})
--- ```
---@param value any
---@param opts? {pretty?: boolean} `pretty`: indented with tabs
---@return string
function json.encode(value, opts) end

--- Decodes a JSON text. `null` is `json.null` and arrays come back marked
--- as arrays, so `json.encode(json.decode(s))` loses neither `[]` nor
--- `null`. On invalid text it returns `nil`, a message with line and
--- column, and the code `"invalid"`.
---
--- ```lua
--- local value, err = json.decode(text)
--- if not value then error(err) end  -- json.decode: line 3, column 8: unexpected character 'x'
--- ```
---@param text string
---@return any? value
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function json.decode(text) end

--- Marks a table (or a new one, without an argument) as a JSON array and
--- returns it. Fails if the table already has another metatable.
---
--- ```lua
--- json.encode(json.array())  --> []
--- ```
---@generic T: table
---@param t? T
---@return T
function json.array(t) end

return json
