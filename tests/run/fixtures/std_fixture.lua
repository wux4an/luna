-- @std.test fixture: tests that pass and that fail on purpose.
-- tests/run/run.sh runs it with `luna run` and checks the output line by line.
local test = require("@std.test")

test("passes", function()
    test.eq(1 + 1, 2)
    test.ok(true)
    test.neq({1}, {2})
end)

test("scalar eq", function()
    test.eq(3, 2)
end)

test("deep eq", function()
    test.eq({a = {1, 2, {x = "y"}}}, {a = {1, 2, {x = "z"}}})
end)

test("eq with a message", function()
    test.eq("a", "b", "own message")
end)

test.describe("group", function()
    test.describe("sub", function()
        test("nested", function() test.ok(true) end)
    end)
    test("fails", function() test.fail("on purpose") end)
end)

test.each({{name = "one", n = 1}, {n = 2}}, function(case)
    test.eq(case.n, 1)
end)

test("raises", function()
    local message = test.raises(function() error("boom") end, "boom")
    test.ok(message:find("boom", 1, true))
end)

test("raises without an error", function()
    test.raises(function() end)
end)

test("own error", function()
    local t = nil
    return t.field
end)

test.describe("describe that breaks", function()
    error("outside a test")
end)

print("own output")
test.run("after", function() end)
