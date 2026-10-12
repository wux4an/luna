-- luna as a client of OpenSSL's s_server -rev: arg[1] port, arg[2] version, arg[3] alpn
local tls = require("@std.tls")
local D = "tests/std/tls_data/"
local opts = {ca = D .. "ca.pem", hostname = "localhost", timeout = 10, versions = {min = arg[2], max = arg[2]}}
if arg[3] and arg[3] ~= "" then opts.alpn = {arg[3]} end
local conn, message, code = tls.connect("127.0.0.1", tonumber(arg[1]), opts)
if not conn then print("FAIL", message, code) os.exit(1) end
assert(conn:write("ping from luna\n"))
print("connected", conn:version(), conn:cipher(), conn:alpn(), "reply:", conn:read_line({timeout = 5}))
conn:close()
