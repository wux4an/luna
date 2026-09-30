-- A mixed @std module (fs: Lua over a native core) in a binary.
local fs = require("@std.fs")
print(require("std.fs") == fs)
print(select(3, fs.read("does/not/exist")))
