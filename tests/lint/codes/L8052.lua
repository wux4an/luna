local M = {}

--- Returns one.
function M.one() return 1 end --! L8052

--- Documented.
---@return integer
function M.two() return 2 end

--- Returns three, and sees one.
---@see M.one
---@return integer
function M.three() return 3 end

--- Sees one, returns a value and says nothing of it.
---@see M.one
---@deprecated
function M.four() return 4 end --! L8052

--- Returns nothing.
function M.none() end

return M
