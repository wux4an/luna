local fs = require("@std.fs")
local ok = fs.is_file("a")
if ok == true then print(1) end
if ok == false then print(1) end
if ok ~= false and fs.is_dir("b") == false then print(1) end
