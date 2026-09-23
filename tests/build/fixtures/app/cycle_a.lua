local M = {name = "cycle_a"}
function M.b() return require("cycle_b") end
return M
