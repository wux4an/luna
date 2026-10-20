local fs = require("@std.fs")
local unused = 1
print(fs.raed("x"))
prnt("y")
---@diagnostic disable-next-line: undefined-global
quiet()
