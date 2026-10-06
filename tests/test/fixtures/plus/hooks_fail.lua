-- A failing test still runs after_each and undoes its mocks.
local test = require("@std.test")

local t = {value = 1}
local cleaned = false
test.after_each(function() cleaned = true end)
test("fails with a mock", function()
    test.mock(t, "value", 2)
    test.eq(t.value, 3)
end)
test("after the failure", function()
    test.eq({t.value, cleaned}, {1, true})
end)
