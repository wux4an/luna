local fs = require("@std.fs")
local ok = fs.is_file("a")
if ok then print(1) end
if not ok then print(1) end
if ok and not (fs.is_dir("b")) then print(1) end
