-- @std.crypto without TLS: its TLS part stays out.
local crypto = require("@std.crypto")
print(#crypto.hash("sha256", "x"))
