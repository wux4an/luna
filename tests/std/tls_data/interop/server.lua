-- luna as a server for OpenSSL's s_client: serves arg[1] connections on arg[2]
local tls = require("@std.tls")
local D = "tests/std/tls_data/"
local opts = {cert = D .. "server.pem", key = D .. "server.key", alpn = {"h2", "http/1.1"},
              certs = {["a.example"] = {cert = D .. "a.pem", key = D .. "a.key"}}}
if arg[3] == "mtls" then opts.client_auth = {ca = D .. "ca.pem"} end
local server = assert(tls.listen("127.0.0.1", tonumber(arg[2]), opts))
io.stdout:setvbuf("no")
print("listening")
for _ = 1, tonumber(arg[1]) do
    local conn, message, code = server:accept({timeout = 30})
    if conn then
        local cert = conn:peer_certificate()
        print("accepted", conn:version(), conn:cipher(), conn:alpn(), conn:hostname(), cert and cert.subject)
        conn:write("hello from luna\n")
        conn:shutdown("write")
        conn:read_all({timeout = 5})
        conn:close()
    else
        print("refused", message, code)
    end
end
server:close()
