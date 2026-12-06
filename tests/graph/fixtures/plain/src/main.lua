local greet = require("greet")
local util = require("util")
local tablex = require("@std.tablex")
local int64 = require("std.int64")

print(greet.hello(), util.twice(2), tablex, int64)
