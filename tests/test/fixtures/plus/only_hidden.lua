-- test.only through another name: not found before the file runs.
local test = require("@std.test")
local t = test
t.only("focused", function() end)
test("also runs", function() end)
local s = "test.only(" -- in a string: does not count
