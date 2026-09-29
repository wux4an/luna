-- Never finishes: luna test must kill it at the timeout.
local test = require("@std.test")
test("hangs", function() while true do end end)
