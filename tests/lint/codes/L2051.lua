local kind = "json"
local a = require("handlers." .. kind) --! L2051
local b = require(kind) --! L2051
local c = require("handlers.json")
return {a, b, c}
