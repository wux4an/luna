-- Busy for ~0.5 s, then fails: with -j, files after it finish first.
local test = require("@std.test")
test("slow and wrong", function()
    local start = os.clock()
    while os.clock() - start < 0.5 do end
    test.eq(1, 2)
end)
