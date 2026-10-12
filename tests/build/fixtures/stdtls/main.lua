-- @std.tls: Lua over two cores of @std.crypto (one object) and @std.net.
local tls = require("@std.tls")
print(type(tls.connect))
