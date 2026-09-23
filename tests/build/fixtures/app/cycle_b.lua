local M = {name = "cycle_b"}
function M.a() return require("cycle_a") end
return M
