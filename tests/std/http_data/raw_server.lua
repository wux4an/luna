-- A deliberately small HTTP/1.1 server for @std.http's client tests: it
-- reads requests by hand (not with @std.http's parser, so the two check
-- each other) and answers what `handler(request, conn)` returns, raw. Runs
-- in @std.async tasks on loopback.
local async = require("@std.async")
local net = require("@std.net")

local M = {}

-- One request: {method, target, version, headers = {lowercase = value},
-- list = {{name, value}…}, body}, or nil at the end.
local function read_request(conn)
    local line = conn:read_line()
    if not line or line == "" then return nil end
    local method, target, version = line:match("^(%S+) (%S+) HTTP/(%d%.%d)$")
    local request = {method = method, target = target, version = version, headers = {}, list = {}}
    while true do
        local header = assert(conn:read_line())
        if header == "" then break end
        local name, value = header:match("^([^:]+):%s*(.-)%s*$")
        request.list[#request.list + 1] = {name, value}
        local lower = name:lower()
        request.headers[lower] = request.headers[lower] and request.headers[lower] .. ", " .. value or value
    end
    local length = tonumber(request.headers["content-length"] or "")
    if length then
        request.body = length > 0 and assert(conn:read_exact(length)) or ""
    elseif (request.headers["transfer-encoding"] or ""):find("chunked") then
        local parts = {}
        while true do
            local size = tonumber(assert(conn:read_line()):match("^%x+"), 16)
            if size == 0 then
                while assert(conn:read_line()) ~= "" do end
                break
            end
            parts[#parts + 1] = assert(conn:read_exact(size))
            assert(conn:read_line() == "")
        end
        request.body = table.concat(parts)
    else
        request.body = ""
    end
    return request
end

M.read_request = read_request

---Starts a server: `handler(request, conn)` returns the raw response (a
---string, or nil when it wrote one itself or wants to hang up). Returns
---the server's base URL and an object with `requests` (every request
---seen), `connections` (how many accepted) and `close()`. `listener` is
---a server of @std.net (a TCP one on loopback by default).
function M.start(handler, listener)
    local server = listener or assert(net.tcp.listen("127.0.0.1", 0))
    local _, port = server:address()
    local state = {requests = {}, connections = 0}
    async.spawn({detached = true}, function()
        while true do
            local conn = server:accept()
            if not conn then return end
            state.connections = state.connections + 1
            async.spawn({detached = true}, function()
                while true do
                    local ok, request = pcall(read_request, conn)
                    if not ok or not request then break end
                    state.requests[#state.requests + 1] = request
                    local response = handler(request, conn)
                    if not response then break end
                    if not conn:write(response) then break end
                    if (request.headers.connection or ""):lower() == "close" then break end
                end
                conn:close()
            end)
        end
    end)
    function state.close() server:close() end
    return port and ("http://127.0.0.1:%d"):format(port), state
end

---A response with `body` and its Content-Length.
function M.response(status, body, headers)
    local lines = {("HTTP/1.1 %d %s"):format(status, status == 200 and "OK" or "Status")}
    for name, value in pairs(headers or {}) do lines[#lines + 1] = name .. ": " .. value end
    lines[#lines + 1] = "Content-Length: " .. #(body or "")
    return table.concat(lines, "\r\n") .. "\r\n\r\n" .. (body or "")
end

return M
