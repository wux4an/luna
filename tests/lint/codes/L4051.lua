local fs = require("@std.fs")
local ok = fs.is_file("a")
if ok == true then print(1) end --! L4051
if false ~= ok then print(1) end --! L4051
local maybe = os.getenv("X")
if maybe == false then print(1) end
if ok then print(1) end
