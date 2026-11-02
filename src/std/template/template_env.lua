---@meta
-- The template functions (internals/specs/std-template.md) as LuaLS sees them:
-- a template that declares its inputs gets them as typed locals of this
-- class on its first line (`local _t = _t0 --[[@as std.template.env ]]`),
-- so they are known inside its `<% %>` blocks and nowhere else. Never
-- loaded by luna.

---@class std.template.env
local env = {}

--- Renders another template at this point; without `data`, it gets this
--- template's data. Names are relative to this template.
---
--- ```lua
--- include("partials/item.lt", {item = item})
--- ```
---@param name string
---@param data? table
function env.include(name, data) end

--- Renders this template's output inside `name`, where it is `content`;
--- without `data`, the layout gets this template's data.
---
--- ```lua
--- layout("layouts/base.lt", {title = title})
--- ```
---@param name string
---@param data? table
function env.layout(name, data) end

--- `s` as text with `&`, `<`, `>`, `"` and `'` escaped (or the escaping
--- function of the template's options).
---@param s any
---@return string
function env.escape(s) end

--- `s` marked as safe: `<%= raw(s) %>` writes it without escaping.
---@param s any
---@return std.template.raw
function env.raw(s) end

return env
