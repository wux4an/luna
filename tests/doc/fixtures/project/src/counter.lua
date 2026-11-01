-- A counter you call.
local M = {}
---@param n integer
function M.reset(n) end

return setmetatable(M, { __call = function(_, start) return start or 0 end })
