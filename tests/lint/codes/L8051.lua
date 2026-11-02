local M = {}

--- Adds.
---@param a number
function M.add(a, b) end --! L8051

--- With self.
function M:method() end

--- Many.
function M.many(...) end --! L8051

--- Not exported.
local function inner(x) return x end

return M
