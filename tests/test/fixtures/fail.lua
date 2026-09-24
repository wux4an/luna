-- Passed explicitly (it does not match the pattern): one test passes and one fails.
local test = require("@std.test")
test("passes", function() test.ok(true) end)
test("fails", function() test.eq(1, 2) end)
