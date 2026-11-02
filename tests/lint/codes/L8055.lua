local M = {}

--- No example.
function M.plain() end --! L8055

--- An example.
---
--- ```lua
--- M.shown()
--- ```
function M.shown() end

--- A file of examples.
---@example examples/f.lua
function M.filed() end

M.value = 1

return M
