local fs = require("@std.fs")
local ok = fs.is_file("a")
if ok then print(1) end
if not ok then print(1) end
if ok ~= false and fs.is_dir("b") == false then print(1) end
