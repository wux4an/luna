-- Proxies for @std.http's client tests, written by hand: an HTTP proxy
-- (absolute-form requests forwarded, CONNECT tunnels) and a SOCKS5 server
-- (RFC 1928, with RFC 1929's user and password), on loopback in tasks.
-- Each records what it was asked.
local async = require("@std.async")
local net = require("@std.net")
local raw = require("http_data.raw_server")

local M = {}

-- Copies one direction until the end.
local function pipe(from, to)
    while true do
        local data = from:read(65536)
        if not data then break end
        if not to:write(data) then break end
    end
    to:shutdown("write")
end

local function tunnel(a, b)
    async.spawn({detached = true}, function() pipe(a, b) end)
    pipe(b, a)
    a:close()
    b:close()
end

local function listen(serve)
    local server = assert(net.tcp.listen("127.0.0.1", 0))
    local _, port = server:address()
    local state = {seen = {}}
    async.spawn({detached = true}, function()
        while true do
            local conn = server:accept()
            if not conn then return end
            async.spawn({detached = true}, function() serve(conn, state) end)
        end
    end)
    function state.close() server:close() end
    return port, state
end

---An HTTP proxy: its URL and its state (`seen`: the request lines and
---Proxy-Authorization of each request).
function M.http()
    local port, state = listen(function(conn, s)
        local request = raw.read_request(conn)
        if not request then return conn:close() end
        s.seen[#s.seen + 1] = {line = request.method .. " " .. request.target,
                               auth = request.headers["proxy-authorization"]}
        if request.method == "CONNECT" then
            local host, p = request.target:match("^(.*):(%d+)$")
            local upstream = net.tcp.connect(host, tonumber(p))
            if not upstream then
                conn:write("HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n")
                return conn:close()
            end
            conn:write("HTTP/1.1 200 Connection Established\r\n\r\n")
            return tunnel(conn, upstream)
        end
        local host, p, path = request.target:match("^http://([^:/]+):?(%d*)(.*)$")
        local upstream = assert(net.tcp.connect(host, tonumber(p) or 80))
        local lines = {request.method .. " " .. (path == "" and "/" or path) .. " HTTP/1.1"}
        for _, pair in ipairs(request.list) do
            local lower = pair[1]:lower()
            if lower ~= "proxy-authorization" and lower ~= "connection" then
                lines[#lines + 1] = pair[1] .. ": " .. pair[2]
            end
        end
        lines[#lines + 1] = "Connection: close"
        upstream:write(table.concat(lines, "\r\n") .. "\r\n\r\n" .. request.body)
        conn:write(upstream:read_all() or "")
        upstream:close()
        conn:close()
    end)
    return ("http://127.0.0.1:%d"):format(port), state
end

---A SOCKS5 server: its port and state (`seen`: {host, port, user} of each
---CONNECT). With `user` and `password`, it requires them.
function M.socks5(user, password)
    return listen(function(conn, s)
        local greeting = conn:read_exact(2)
        local methods = conn:read_exact(greeting:byte(2))
        local want = user and 2 or 0
        if not methods:find(string.char(want), 1, true) then
            conn:write("\5\255")
            return conn:close()
        end
        conn:write("\5" .. string.char(want))
        local got_user
        if user then
            local head = conn:read_exact(2)
            got_user = conn:read_exact(head:byte(2))
            local pass = conn:read_exact(conn:read_exact(1):byte())
            local ok = got_user == user and pass == password
            conn:write(ok and "\1\0" or "\1\1")
            if not ok then return conn:close() end
        end
        local request = conn:read_exact(4)
        local kind, host = request:byte(4), nil
        if kind == 3 then
            host = conn:read_exact(conn:read_exact(1):byte())
        elseif kind == 1 then
            local bytes = conn:read_exact(4)
            host = table.concat({bytes:byte(1, 4)}, ".")
        elseif kind == 4 then
            local bytes = conn:read_exact(16)
            local groups = {}
            for i = 1, 16, 2 do groups[#groups + 1] = ("%x"):format(bytes:byte(i) * 256 + bytes:byte(i + 1)) end
            host = table.concat(groups, ":")
        end
        local pb = conn:read_exact(2)
        local port = pb:byte(1) * 256 + pb:byte(2)
        s.seen[#s.seen + 1] = {host = host, port = port, user = got_user, kind = kind}
        local upstream = net.tcp.connect(host, port)
        if not upstream then
            conn:write("\5\5\0\1\0\0\0\0\0\0")
            return conn:close()
        end
        conn:write("\5\0\0\1\127\0\0\1\0\0")
        tunnel(conn, upstream)
    end)
end

return M
