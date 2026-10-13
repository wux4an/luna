-- The benchmark's floor (bench.sh): @std.net and @std.async alone, no HTTP
-- work. Each connection reads what arrives and answers the same bytes as
-- server.lua, so its rate is the ceiling of the I/O path under @std.http.
local async = require("@std.async")
local net = require("@std.net")
local RESPONSE = "HTTP/1.1 200 OK\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: 11\r\n\r\nhello, luna"
local server = assert(net.tcp.listen("127.0.0.1", 18082, {backlog = 1024}))
while true do
    local conn = server:accept()
    if conn then
        async.spawn({detached = true}, function()
            while true do
                local data = conn:read(4096)
                if not data then break end
                local n = select(2, data:gsub("\r\n\r\n", ""))
                if n > 0 and not conn:write(RESPONSE:rep(n)) then break end
            end
            conn:close()
        end)
    end
end
