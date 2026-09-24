-- A Lua @std module in a binary, with and without the alias: same table.
local test = require("@std.test")
local alias = require("std.test")
print("alias", alias == test)
test("inside the binary", function() test.eq({1, {a = 2}}, {1, {a = 2}}) end)
