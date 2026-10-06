local bench = require("@std.bench")
local opts = {time = 0.05, warmup = 0.01}
bench("concat", function() local _ = "a" .. "b" end, opts)
bench.group("tables", function()
    bench("small", function() local _ = {1} end)
    bench("larger", function() local _ = {1, 2, 3, 4, 5, 6, 7, 8} end)
end, opts)
