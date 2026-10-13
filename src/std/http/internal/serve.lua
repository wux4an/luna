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

-- Headers that frame the message: the writer makes them, a handler's own
-- are dropped (review: a handler's Transfer-Encoding next to the
-- generated Content-Length desynchronizes a proxy).
local FRAMING = {["transfer-encoding"] = true, ["content-length"] = true, connection = true, ["keep-alive"] = true,
                 upgrade = true, trailer = true}

-- The least rate a client must read a file at (bytes per second): a slow
-- reader cannot hold a connection forever with a big file.
local MIN_RATE = 8192

-- Sends a file's bytes (`offset`, `length`) before `deadline`.
local function send_file_part(conn, path, offset, length, deadline)
    local fs = require("@std.fs")
    local f, m, c = fs.open(path, "r")
    if not f then return nil, m, c end
    if offset > 0 then f:seek(offset, "set") end
    local left = length
    while left > 0 do
        local piece = f:read(math.min(left, 65536))
        if not piece then f:close() return nil, "http: the file ended early", "io" end
        left = left - #piece
        local wait = deadline - time.monotonic()
        if wait <= 0 then f:close() return nil, "http: the client reads too slowly", "timeout" end
        local ok, message, code = conn:write(piece, {timeout = wait})
        if not ok then f:close() return nil, message, code end
    end
    f:close()
    return true
end

-- Writes `res` for `request` on `conn`: true, or nil, message, code. The
-- connection is closed by the caller when this fails or `close` is set.
local function write_response(conn, request, res, close, write_timeout)
    local h = res.headers
    local status = res.status
    -- One pass: framing headers out, Date found.
    local lowers, framed, dated = h._lower, false, false
    for i = 1, h._n do
        local name = lowers[i]
        if FRAMING[name] then framed = true elseif name == "date" then dated = true end
    end
    if framed then
        for name in pairs(FRAMING) do h:remove(name) end
    end
    if not dated then headers.append(h, "Date", date()) end
    if close then headers.append(h, "Connection", "close") end
    local opts = {timeout = write_timeout}
    local head_only = request.method == "HEAD" or NO_BODY[status] or status < 200
    if res.stream then
        local chunked = request.version == "1.1"
        if chunked then headers.append(h, "Transfer-Encoding", "chunked") end
        local ok, message, code = conn:write(h1.response_head(status, REASON(status) or "", h), opts)
        if not ok or head_only then return ok, message, code end
        local failure, finished = nil, false
        local function write(data)
            -- A write after the response ended goes nowhere (review: a kept
            -- closure wrote into the next response on the connection).
            if failure or finished then return nil end
            if type(data) ~= "string" then error("stream: write expects a string", 2) end
            if #data == 0 then return true end
            local ok2, m, c = conn:write(chunked and h1.chunk(data) or data, opts)
            if not ok2 then failure = {m, c} return nil end
            return true
        end
        local ran, err = pcall(res.stream, write)
        finished = true
        if not ran then
            if async.is_cancelled(err) then error(err, 0) end
            -- The head is gone: the connection closes, the response never
            -- looks complete (guarantee 5).
            io.stderr:write("http: a stream failed: ", tostring(err), "\n")
            return nil, "http: the stream failed", "io"
        end
        if failure then return nil, failure[1], failure[2] end
        if chunked then return conn:write(h1.last_chunk(), opts) end
        return true
    end
    if res.file or res.parts then
        local total = 0
        if res.file then
            total = res.file.length
        else
            for _, part in ipairs(res.parts) do total = total + (part.length or #part) end
        end
        headers.append(h, "Content-Length", tostring(total))
        local ok, message, code = conn:write(h1.response_head(status, REASON(status) or "", h), opts)
        if not ok or head_only then return ok, message, code end
        local deadline = time.monotonic() + write_timeout + total / MIN_RATE
        if res.file then return send_file_part(conn, res.file.path, res.file.offset, res.file.length, deadline) end
        for _, part in ipairs(res.parts) do
            if type(part) == "string" then
                ok, message, code = conn:write(part, {timeout = math.max(0.001, deadline - time.monotonic())})
            else
                ok, message, code = send_file_part(conn, part.path, part.offset, part.length, deadline)
            end
            if not ok then return nil, message, code end
        end
        return true
    end
    local body = res.body or ""
    if not NO_BODY[status] and status >= 200 then headers.append(h, "Content-Length", tostring(#body)) end
    local head = h1.response_head(status, REASON(status) or "", h)
    if head_only then return conn:write(head, opts) end
    if #body <= 65536 then return conn:write(head .. body, opts) end
    local ok, message, code = conn:write(head, opts)
    if not ok then return nil, message, code end
    return conn:write(body, {timeout = write_timeout + #body / MIN_RATE})
end
M.write_response = write_response

-- A bare response for a request that never reached the application.
local function refuse(conn, status, message)
    local text = (message or REASON(status) or "") .. "\n"
    conn:write(("HTTP/1.1 %d %s\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %d\r\n"
                .. "Connection: close\r\nDate: %s\r\n\r\n%s"):format(status, REASON(status) or "", #text, date(), text),
               {timeout = 1})
end

-- The requests of one connection, until it ends.
local function serve_requests(server, conn, info, dispatch, entry)
    local limits, timeouts = server.limits, server.timeouts
    local reader = h1.reader(conn, "request", {head_bytes = limits.header_bytes, url_bytes = limits.url_bytes,
                                               fields = limits.header_count})
    if info.initial then reader.data, info.initial = info.initial, nil end
    info.reader, info.conn, info.settings = reader, conn, server
    local first = true
    while not server.closing do
        entry.idle = true
        local request, message, code, kind
        if server.sweeping then
            -- The wait has no timer of its own: the server's sweep closes the
            -- connection at its deadline (idle until the first byte, then the
            -- header timeout), which is cheaper than a timer per request.
            entry.deadline = time.monotonic() + (first and timeouts.header or timeouts.idle)
            reader.on_first_byte = function() entry.deadline = time.monotonic() + timeouts.header end
            request, message, code, kind = reader:head()
            entry.deadline = nil
            if not request and entry.timed_out then message, code = nil, nil end
        else
            request, message, code, kind = reader:head(timeouts.header, first and timeouts.header or timeouts.idle)
        end
        first = false
        entry.idle = false
        if not request then
            if code == "too_long" then
                refuse(conn, kind == "url" and 414 or 431)
            elseif code == "invalid" then
                refuse(conn, 400, "malformed request")
            end
            return
        end
        local expect = headers.first(request.headers, "expect")
        -- An HTTP/1.0 client's Expect is ignored (RFC 9110 §10.1.1).
        if request.version ~= "1.1" then expect = nil end
        if expect and expect:lower() ~= "100-continue" then
            refuse(conn, 417)
            return
        end
        if request.content_length and request.content_length > limits.body_bytes and expect then
            -- A body announced too large is refused before it is sent.
            refuse(conn, 413)
            return
        end
        local res, close = dispatch(request, info)
        if res == nil then return end   -- dropped, or the connection was taken (an upgrade)
        entry.cleanup = res.cleanup
        -- What the handler did not read of the body is drained (a little) or
        -- the connection closes.
        -- After an upgrade request answered without upgrading, the bytes
        -- that follow are not HTTP: the connection ends.
        local keep = request.keep_alive and server.keepalive and not close and not server.closing
            and not reader.upgraded
        -- A stream to an HTTP/1.0 client ends with the connection: it has
        -- no chunks to mark its end (review).
        if res.stream and request.version ~= "1.1" then keep = false end
        -- A handler's "Connection: close" is honored (the header itself is
        -- the writer's to make).
        if headers.has(res.headers, "connection") and res.headers:get("Connection"):lower():find("close", 1, true) then
            keep = false
        end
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
            entry.cleanup = nil
        end
        if not ok or not keep then return end
    end
end

-- Serves one connection until it ends. `server` holds the settings and
-- the state shared with shutdown (the accept loop counted the connection
-- in `server.active`); `dispatch(request, info)` answers. Whatever
-- happens inside (a failure, a cancellation), the connection is closed,
-- its uploads removed and its place given back (review: a stream that
-- raised leaked all three).
function M.connection(server, conn, info, dispatch)
    local entry = {conn = conn, idle = true}
    server.connections[entry] = true
    local ok, err = pcall(function()
        if server.tls_config then
            -- The TLS handshake runs in the connection's own task, bounded by
            -- the header timeout and max_connections (review: a pool of 64
            -- handshakes in front of accept let 64 silent clients shut HTTPS).
            local tls = require("@std.tls")
            local secured = tls.wrap(conn, server.tls_config)
            if not secured then return end
            conn = secured
            entry.conn = conn
            if conn:alpn() == "h2" then
                info.http2 = true
                return require("@std.http.internal.h2").serve(server, conn, info, dispatch, entry)
            end
        elseif server.h2c then
            -- HTTP/2 by prior knowledge: the client starts with the preface.
            local h2 = require("@std.http.internal.h2")
            local first = ""
            while #first < #h2.PREFACE and h2.PREFACE:sub(1, #first) == first do
                local more = conn:read(65536, {timeout = server.timeouts.header})
                if not more then return end
                first = first .. more
            end
            if first:sub(1, #h2.PREFACE) == h2.PREFACE then
                info.http2 = true
                return h2.serve(server, conn, info, dispatch, entry, first)
            end
            info.initial = first
        end
        serve_requests(server, conn, info, dispatch, entry)
    end)
    if entry.cleanup then
        for _, fn in ipairs(entry.cleanup) do pcall(fn) end
    end
    server.connections[entry] = nil
    entry.conn:close()
    server.active = server.active - 1
    if server.room then
        local room = server.room
        server.room = nil
        room:set()
    end
    if server.active == 0 and server.drained then server.drained:set() end
    if not ok then
        if async.is_cancelled(err) then error(err, 0) end
        io.stderr:write("http: a connection failed: ", tostring(err), "\n")
    end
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

-- TLS for the listeners when `opts.tls` asks for it: a server
-- configuration the connections' tasks wrap with (the listeners stay
-- plain). Returns the list, or nil, message, code.
function M.secure(list, opts)
    if not opts.tls then return list end
    local tls = require("@std.tls")
    local function configure(given)
        local tls_opts = {}
        for k, v in pairs(given) do tls_opts[k] = v end
        tls_opts.alpn = tls_opts.alpn or (opts.http2 ~= false and {"h2", "http/1.1"} or {"http/1.1"})
        tls_opts.timeout = tls_opts.timeout or opts.timeouts.header
        return tls.server_config(tls_opts)
    end
    local ok, message, code
    if opts.tls._acme then
        -- @std.http.acme: it sets opts.tls_config now and whenever the
        -- certificate changes.
        ok, message, code = opts.tls:attach(opts, configure)
    else
        opts.tls_config, message, code = configure(opts.tls)
        ok = opts.tls_config ~= nil
    end
    if not ok then
        for _, x in ipairs(list) do x.server:close() end
        return nil, message, code
    end
    return list
end

-- Opens the listeners of `addresses`: a list, or nil, message, code.
function M.open(addresses, opts)
    local list, message, code = M.bind(addresses, opts)
    if not list then return nil, message, code end
    return M.secure(list, opts)
end

-- Closes the connections whose deadline passed, every quarter second,
-- until the server closes.
function M.sweep(server)
    server.sweeping = true
    return async.spawn({detached = true}, function()
        while not server.closing do
            async.sleep(0.25)
            local now = time.monotonic()
            for entry in pairs(server.connections) do
                if entry.deadline and now > entry.deadline then
                    entry.timed_out = true
                    entry.deadline = nil
                    entry.conn:close()
                end
            end
        end
    end)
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
                    -- Every listener's loop may have accepted at once: the
                    -- limit holds before the connection is served.
                    while server.active >= server.max_connections and not server.closing do
                        server.room = server.room or async.event()
                        server.room:wait()
                    end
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
