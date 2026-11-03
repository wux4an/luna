local M = {}

--- No example.
function M.plain() end --! L8055

--- An example.
---
--- ```lua
--- M.shown()
--- ```
function M.shown() end

--- An example before the tags.
---
--- ```lua
--- M.tagged()
--- ```
---@see M.shown
---@deprecated
---@version >5.1
function M.tagged() end

--- A `---@see` and no example.
---@see M.shown
function M.seen_plain() end --! L8055

--- A file of examples.
---@example examples/f.lua
function M.filed() end

M.value = 1

return M
