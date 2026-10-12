-- One format of @std.compress: only its library goes in.
local gzip = require("@std.compress.gzip")
print(gzip.decompress(gzip.compress("gzip only")))
