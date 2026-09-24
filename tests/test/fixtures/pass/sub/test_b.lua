local test = require("std.test")
print("hello from the test")
test("in a subdirectory", function() test.ok(true) end)
