-- A Lua @std module (no dependencies) in a binary, with and without the
-- alias: same table.
local tablex = require("@std.tablex")
local alias = require("std.tablex")
print("alias", alias == tablex)
print(table.concat(tablex.keys({b = 1, a = 2, c = 3}), ","))
