-- The server interop.sh talks to: one app on 8080 (HTTP/1.1 and h2c by
-- prior knowledge) and 8443 (TLS: h2 and HTTP/1.1 by ALPN), with the test
-- certificates of tests/std/tls_data/.
local async = require("@std.async")
local server = require("@std.http.server")
local function app()
    local a = server.app()
    a:get("/", function(c) return c:text("hello, interop") end)
    a:post("/echo", function(c) return c:text(c:body()) end)
    a:get("/big", function(c) return c:text(("0123456789abcdef"):rep(65536)) end)
    a:websocket("/ws", function(ws)
        while true do
            local data, kind = ws:receive()
            if not data then return end
            ws:send(data, {binary = kind == "binary"})
        end
    end, {origins = "*", compress = true, max = 16 * 1024 * 1024})
    return a
end
async.spawn(function() assert(app():listen("0.0.0.0:8080", {http2 = "h2c", banner = false})) end)
assert(app():listen("0.0.0.0:8443", {banner = false, tls = {cert = "tests/std/tls_data/server.pem",
                                                              key = "tests/std/tls_data/server.key"}}))
