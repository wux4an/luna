-- Discovered by pattern; uses a module from lib/ (same package.path as luna run).
local test = require("@std.test")
local util = require("util")

test("module from lib/", function() test.eq(util.answer, 42) end)
test("arg[0] is the file", function() test.ok(arg[0]:find("a_test.lua", 1, true)) end)
