-- @std.http's serving (docs/specs/std-http.md, "Listening" and "Guarantees
-- of a server"): listeners, one task per connection, HTTP/1.1 requests
-- read with the limits and timeouts of `listen`, answers written, and the
-- graceful shutdown. The application's dispatch (routing, middlewares,
-- errors) is the server's (@std.http.server). Internal.

local async = require("@std.async")
local context = require("@std.http.internal.context")
local dates = require("@std.http.internal.dates")
local h1 = require("@std.http.internal.h1")
local headers = require("@std.http.internal.headers")
local net = require("@std.net")
local time = require("@std.time")

local M = {}

-- The Date header, made once a second.
local date_text, date_second = nil, nil
local function date()
    local now = os.time()
    if now ~= date_second then
        date_second, date_text = now, dates.format(now)
    end
    return date_text
end

-- The status line and headers of `res`, with what the wire needs.
local REASON = context.TEXT

local NO_BODY = {[204] = true, [304] = true}

-- Writes `res` for `request` on `conn`: true, or nil, message, code. The
-- connection is closed by the caller when this fails or `close` is set.
local function write_response(conn, request, res, close, write_timeout)
    local h = res.headers
    local status = res.status
    if not headers.has(h, "date") then headers.append(h, "Date", date()) end
    if close then h:set("Connection", "close") end
    local opts = {timeout = write_timeout}
    local head_only = request.method == "HEAD" or NO_BODY[status] or status < 200
    if res.stream then
        h:remove("Content-Length")
        local chunked = request.version == "1.1"
        if chunked then h:set("Transfer-Encoding", "chunked") end
        local ok, message, code = conn:write(h1.response_head(status, REASON(status) or "", h), opts)
        if not ok or head_only then return ok, message, code end
        local failure
        local function write(data)
            if failure then return nil end
            if type(data) ~= "string" then error("stream: write expects a string", 2) end
            if #data == 0 then return true end
            local ok2, m, c = conn:write(chunked and h1.chunk(data) or data, opts)
            if not ok2 then failure = {m, c} return nil end
            return true
        end
        res.stream(write)
        if failure then return nil, failure[1], failure[2] end
        if chunked then return conn:write(h1.last_chunk(), opts) end
        return true
    end
    if res.file then
        local file = res.file
        h:set("Content-Length", file.length)
        local ok, message, code = conn:write(h1.response_head(status, REASON(status) or "", h), opts)
        if not ok or head_only then return ok, message, code end
        local fs = require("@std.fs")
        local f, m, c = fs.open(file.path, "r")
        if not f then return nil, m, c end
        if file.offset > 0 then f:seek(file.offset, "set") end
        local left = file.length
        while left > 0 do
            local piece = f:read(math.min(left, 65536))
            if not piece then f:close() return nil, "http: the file ended early", "io" end
            left = left - #piece
            ok, message, code = conn:write(piece, opts)
            if not ok then f:close() return nil, message, code end
        end
        f:close()
        return true
    end
    local body = res.body or ""
    if not NO_BODY[status] and status >= 200 then
        if headers.has(h, "content-length") then h:set("Content-Length", #body)
        else headers.append(h, "Content-Length", tostring(#body)) end
    end
    local head = h1.response_head(status, REASON(status) or "", h)
    if head_only then return conn:write(head, opts) end
    if #body <= 65536 then return conn:write(head .. body, opts) end
    local ok, message, code = conn:write(head, opts)
    if not ok then return nil, message, code end
    return conn:write(body, opts)
end
M.write_response = write_response

-- A bare response for a request that never reached the application.
local function refuse(conn, status, message)
    local text = (message or REASON(status) or "") .. "\n"
    conn:write(("HTTP/1.1 %d %s\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %d\r\n"
                .. "Connection: close\r\nDate: %s\r\n\r\n%s"):format(status, REASON(status) or "", #text, date(), text),
               {timeout = 1})
end

-- Serves one connection until it ends. `server` holds the settings and
-- the state shared with shutdown (the accept loop counted the connection
-- in `server.active`); `dispatch(request, info)` answers.
function M.connection(server, conn, info, dispatch)
    local limits, timeouts = server.limits, server.timeouts
    local reader = h1.reader(conn, "request", {head_bytes = limits.header_bytes, url_bytes = limits.url_bytes,
                                               fields = limits.header_count})
    info.reader, info.conn, info.settings = reader, conn, server
    local entry = {conn = conn, idle = true}
    server.connections[entry] = true
    local first = true
    while not server.closing do
        entry.idle = true
        local request, message, code, kind = reader:head(timeouts.header, first and timeouts.header or timeouts.idle)
        first = false
        entry.idle = false
        if not request then
            if code == "too_long" then
                refuse(conn, kind == "url" and 414 or 431)
            elseif code == "invalid" then
                refuse(conn, 400, "malformed request")
            end
            break
        end
        if request.upgrade and not server.upgrades then
            refuse(conn, 400, "upgrades are not served here")
            break
        end
        local expect = request.headers.expect
        if expect and expect:lower() ~= "100-continue" then
            refuse(conn, 417)
            break
        end
        if request.content_length and request.content_length > limits.body_bytes and expect then
            -- A body announced too large is refused before it is sent.
            refuse(conn, 413)
            break
        end
        local res, close = dispatch(request, info)
        if res == nil then break end   -- dropped, or the connection was taken (an upgrade)
        -- What the handler did not read of the body is drained (a little) or
        -- the connection closes.
        local keep = request.keep_alive and server.keepalive and not close and not server.closing
        if keep and reader.in_body then
            local left, deadline = 262144, time.monotonic() + 1
            while reader.in_body do
                local piece = reader:body(math.max(0.001, deadline - time.monotonic()))
                if not piece then
                    if reader.failure then keep = false end
                    break
                end
                left = left - #piece
                if left < 0 then keep = false break end
            end
        end
        local ok = write_response(conn, request, res, not keep, timeouts.write)
        if res.cleanup then
            for _, fn in ipairs(res.cleanup) do pcall(fn) end
        end
        if not ok or not keep then break end
    end
    server.connections[entry] = nil
    conn:close()
    server.active = server.active - 1
    if server.room then
        local room = server.room
        server.room = nil
        room:set()
    end
    if server.active == 0 and server.drained then server.drained:set() end
end

-- Addresses: ":8080", "host:port", "[::1]:8080", 8080, "unix:/path".
function M.parse_address(addr)
    if type(addr) == "number" then return {host = "*", port = addr} end
    if type(addr) ~= "string" then return nil end
    local path = addr:match("^unix:(.+)$")
    if path then return {unix = path} end
    local host, port = addr:match("^%[([^%]]+)%]:(%d+)$")
    if not host then host, port = addr:match("^([^:]*):(%d+)$") end
    if not port then return nil end
    port = tonumber(port)
    if port > 65535 then return nil end
    return {host = host == "" and "*" or host, port = port}
end

-- Binds the sockets of `addresses` (plain TCP or Unix): a list of
-- {server, address}, or nil, message, code.
function M.bind(addresses, opts)
    local list = {}
    for _, a in ipairs(addresses) do
        local server, message, code
        if a.unix then
            server, message, code = net.unix.listen(a.unix, {backlog = opts.backlog})
        else
            server, message, code = net.tcp.listen(a.host, a.port, {backlog = opts.backlog})
        end
        if not server then
            for _, l in ipairs(list) do l.server:close() end
            return nil, message, code
        end
        list[#list + 1] = {server = server, address = a}
    end
    return list
end

-- The sockets a process inherited, from descriptor `first` on, one per
-- address (a worker's, or systemd's socket activation).
function M.inherit(addresses, first)
    local list = {}
    for i, a in ipairs(addresses) do
        local fd = first + i - 1
        local server, message, code
        if a.unix then server, message, code = net.unix.from_fd(fd) else server, message, code = net.tcp.from_fd(fd) end
        if not server then
            for _, l in ipairs(list) do l.server:close() end
            return nil, message, code
        end
        list[#list + 1] = {server = server, address = a}
    end
    return list
end

-- TLS over the listeners when `opts.tls` asks for it.
function M.secure(list, opts)
    if not opts.tls then return list end
    local tls = require("@std.tls")
    local tls_opts = {}
    for k, v in pairs(opts.tls) do tls_opts[k] = v end
    tls_opts.alpn = tls_opts.alpn or {"http/1.1"}
    tls_opts.timeout = tls_opts.timeout or opts.timeouts.header
    for _, l in ipairs(list) do
        local secured, message, code = tls.server(l.server, tls_opts)
        if not secured then
            for _, x in ipairs(list) do x.server:close() end
            return nil, message, code
        end
        l.server = secured
    end
    return list
end

-- Opens the listeners of `addresses`: a list, or nil, message, code.
function M.open(addresses, opts)
    local list, message, code = M.bind(addresses, opts)
    if not list then return nil, message, code end
    return M.secure(list, opts)
end

-- Accepts on every listener until they close, at most `max_connections`
-- at once (the next waits for a place).
function M.accept_loop(server, listeners, handle)
    local tasks = {}
    for _, l in ipairs(listeners) do
        tasks[#tasks + 1] = async.spawn({detached = true}, function()
            while true do
                while server.active >= server.max_connections do
                    server.room = server.room or async.event()
                    server.room:wait()
                end
                local conn, _, code = l.server:accept()
                if not conn then
                    if server.closing or code == "closed" then return end
                    -- A client's failure (a TLS handshake) goes unnoticed; out of
                    -- descriptors, the server waits a little for some to free.
                    if code == "limit" or code == "memory" then async.sleep(0.05) end
                else
                    -- Counted now, before the next accept, so the limit holds.
                    server.active = server.active + 1
                    async.spawn({detached = true}, handle, conn, l)
                end
            end
        end)
    end
    return tasks
end

return M
