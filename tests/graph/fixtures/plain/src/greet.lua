local util = require("util")
local tablex = require("@std.tablex")

return { hello = function() return "hello" .. tostring(util) .. tostring(tablex) end }
