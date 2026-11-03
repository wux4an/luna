local M = {}

--- Adds.
---@param a number
function M.add(a, b) end --! L8051

--- Typed, with a `---@see` between the tags.
---@param a number
---@see M.add
---@param b number
function M.seen(a, b) end

--- With self.
function M:method() end

--- Many.
function M.many(...) end --! L8051

--- Not exported.
local function inner(x) return x end

return M
