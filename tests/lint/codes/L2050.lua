local fs = require("@std.fs")
fs.write("out.txt", "data") --! L2050
fs.mkdir("dir") --! L2050
assert(fs.write("out.txt", "data"))
local ok, err = fs.write("out.txt", "data")
print(ok, err)
print(fs.read("out.txt"))
local function mine() return nil, "no" end
mine()
