-- Busy for ~1.5 s, then passes: killed by --timeout 1, fine with --timeout 0.
local test = require("@std.test")
test("slow but fine", function()
    local start = os.clock()
    while os.clock() - start < 1.5 do end
end)
