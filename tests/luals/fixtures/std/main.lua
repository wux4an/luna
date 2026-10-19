-- @std through both names: a misspelled member and a wrong argument must
-- be reported (LuaLS knows each module's functions and types).
local fs = require("@std.fs")
local json = require("std.json")
print(json.encodee({}), fs.read(42))
