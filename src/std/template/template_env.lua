---@meta
-- The names a template sees besides its inputs (docs/specs/std-template.md):
-- LuaLS definitions for code inside `<% %>` blocks, which `luna lsp` loads
-- for templates. Never loaded by luna; ignored by the repository's
-- .luarc.json so these globals do not leak into other files.

--- Renders another template at this point; without `data`, it gets this
--- template's data. Names are relative to this template.
---
--- ```lua
--- include("partials/item.lt", {item = item})
--- ```
---@param name string
---@param data? table
function include(name, data) end

--- Renders this template's output inside `name`, where it is `content`;
--- without `data`, the layout gets this template's data.
---
--- ```lua
--- layout("layouts/base.lt", {title = title})
--- ```
---@param name string
---@param data? table
function layout(name, data) end

--- `s` as text with `&`, `<`, `>`, `"` and `'` escaped (or the escaping
--- function of the template's options).
---@param s any
---@return string
function escape(s) end

--- A value written without escaping.
---@class std.template.raw

--- `s` marked as safe: `<%= raw(s) %>` writes it without escaping.
---@param s any
---@return std.template.raw
function raw(s) end
