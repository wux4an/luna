-- The benchmark's load (by hand, with server.lua): N connections, each
-- sending requests one after another (keep-alive), for SECONDS:
--   luna run tests/std/http_data/bench/load.lua [N=50] [SECONDS=5]
local async = require("@std.async")
local net = require("@std.net")
local time = require("@std.time")
local N, SECONDS = tonumber(arg[1] or 50), tonumber(arg[2] or 5)
local count, stop = 0, false
local request = "GET / HTTP/1.1\r\nHost: x\r\n\r\n"
local started = time.monotonic()
async.group(function(g)
    for _ = 1, N do
        g:spawn(function()
            local conn = assert(net.tcp.connect("127.0.0.1", 18080))
            while time.monotonic() - started < SECONDS do
                conn:write(request)
                -- the response is small: read until its body arrives
                local got = ""
                while not got:find("hello, luna", 1, true) do
                    local piece = conn:read(4096)
                    if not piece then return end
                    got = got .. piece
                end
                count = count + 1
            end
            conn:close()
        end)
    end
end)
print(("%d requests in %.1f s: %.0f req/s"):format(count, time.monotonic() - started, count / (time.monotonic() - started)))
