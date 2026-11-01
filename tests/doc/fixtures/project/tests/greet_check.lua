local test = require("@std.test")
local greet = require("greet")
test("hello", function() test.eq(greet.hello("Ada"), "Hello, Ada!") end)
