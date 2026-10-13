-- @std.http's HTTP/2 (docs/specs/std-http.md, "HTTP/2"): the server's
-- connections (one task per stream, the same dispatch as HTTP/1) and the
-- client's (streams multiplexed on one connection), over the native
-- session (src/std/http/h2.c). Internal.

local core = require("@std.http.native.h2")
local headers = require("@std.http.internal.headers")
local time = require("@std.time")

local M = {}

-- Streams a connection serves at once (SETTINGS_MAX_CONCURRENT_STREAMS),
-- and handlers it runs at once.
local MAX_STREAMS = 100

M.PREFACE = "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"

-- Headers that belong to one HTTP/1 connection, never sent in HTTP/2
-- (RFC 9113 §8.2.2).
local CONNECTION_SPECIFIC = {connection = true, ["keep-alive"] = true, ["proxy-connection"] = true,
                             ["transfer-encoding"] = true, upgrade = true}

-- The {name, value, ...} list of a headers value, names in lower case.
local function flat(h, skip_length)
    local list = {}
    local lowers, values = h._lower, h._values
    for i = 1, h._n do
        local name = lowers[i]
        if not CONNECTION_SPECIFIC[name] and not (skip_length and name == "content-length") then
            list[#list + 1] = name
            list[#list + 1] = values[i]
        end
    end
    return list
end
M.flat = flat

-- A wait for something to happen on a stream (with @std.async), or nil.
local function event()
    local async = package.loaded["@std.async"]
    return async and async.event() or nil
end

-- Server ----------------------------------------------------------------------------

-- A stream's request body, read like an HTTP/1 reader's (context.lua).
local StreamReader = {}
StreamReader.__index = StreamReader

function StreamReader:body(timeout)
    local s = self.stream
    local deadline = timeout and time.monotonic() + timeout
    while true do
        if s.head <= s.tail then
            local piece = s.queue[s.head]
            s.queue[s.head] = nil
            s.head = s.head + 1
            s.conn_state.sess:consume(s.id, #piece)
            s.conn_state.flush()
            return piece
        end
        if s.ended then
            self.in_body = false
            return nil
        end
        if s.closed then
            self.failure = {"http2: the stream was reset", "reset"}
            return nil, "http2: the stream was reset", "reset"
        end
        local left = deadline and deadline - time.monotonic()
        if left and left <= 0 then return nil, "http2: the body came too slowly", "timeout" end
        local async = package.loaded["@std.async"]
        if not s.signal then s.signal = async.event() end
        s.signal:clear()
        if left then async.timeout(left, function() s.signal:wait() end) else s.signal:wait() end
    end
end

function StreamReader:pending() return false end
function StreamReader:rest() return "" end

local function wake(s)
    if s.signal then s.signal:set() end
end

-- The request of a stream's headers, or nil and a reason.
local function request_of(list, info)
    local h = headers.new()
    local method, path, authority, scheme
    for i = 1, #list, 2 do
        local name, value = list[i], list[i + 1]
        if name == ":method" then method = value
        elseif name == ":path" then path = value
        elseif name == ":authority" then authority = value
        elseif name == ":scheme" then scheme = value
        elseif name:sub(1, 1) ~= ":" then headers.append(h, name, value) end
    end
    if not method or not path or (method ~= "CONNECT" and not scheme) then return nil end
    -- :authority wins over Host (RFC 9113 §8.3.1); both, and different,
    -- is a malformed request.
    if authority then
        local host = headers.first(h, "host")
        if host and host:lower() ~= authority:lower() then return nil end
        if not host then headers.append(h, "host", authority) end
    end
    local length = headers.first(h, "content-length")
    return {method = method, target = path, version = "2", headers = h, keep_alive = true,
            content_length = length and tonumber(length), upgrade = false, chunked = false, complete = false}
end

-- Sends the response `res` of `request` on stream `s`.
local function respond(state, s, request, res)
    local sess = state.sess
    local h = res.headers
    if not headers.has(h, "date") then headers.append(h, "date", state.date()) end
    local status = res.status
    local head_only = request.method == "HEAD" or status == 204 or status == 304
    local async = package.loaded["@std.async"]
    -- Waits while too much of the stream's body is waiting for its window.
    local function drain(buffered)
        while buffered and buffered > 262144 and not s.closed do
            state.flush()
            if not s.window then s.window = async.event() end
            s.window:clear()
            local _, _, code = async.timeout(state.settings.timeouts.write, function() s.window:wait() end)
            if code == "timeout" then return false end
            buffered = sess:send(s.id, "", false)
        end
        return not s.closed
    end
    if res.stream then
        sess:submit_response(s.id, status, flat(h, true), not head_only)
        state.flush()
        if head_only then return true end
        local failure, finished = false, false
        local function write(data)
            if failure or finished or s.closed then return nil end
            if #data == 0 then return true end
            local buffered = sess:send(s.id, data, false)
            state.flush()
            if not drain(buffered) then failure = true return nil end
            return true
        end
        local ok, err = pcall(res.stream, write)
        finished = true
        if not ok then
            if async.is_cancelled(err) then error(err, 0) end
            -- The stream is reset: a partial body never looks complete.
            sess:rst(s.id, 2)
            state.flush()
            return false
        end
        sess:send(s.id, "", true)
        state.flush()
        return true
    end
    if res.file or res.parts then
        local total = 0
        if res.file then total = res.file.length else
            for _, part in ipairs(res.parts) do total = total + (part.length or #part) end
        end
        h:set("content-length", total)
        sess:submit_response(s.id, status, flat(h), not head_only)
        state.flush()
        if head_only then return true end
        local fs = require("@std.fs")
        local parts = res.parts or {{path = res.file.path, offset = res.file.offset, length = res.file.length}}
        for _, part in ipairs(parts) do
            if type(part) == "string" then
                if not drain(sess:send(s.id, part, false)) then return false end
            else
                local f = fs.open(part.path, "r")
                if not f then sess:rst(s.id, 2) state.flush() return false end
                if part.offset > 0 then f:seek(part.offset, "set") end
                local left = part.length
                while left > 0 do
                    local piece = f:read(math.min(left, 65536))
                    if not piece then break end
                    left = left - #piece
                    if not drain(sess:send(s.id, piece, false)) then f:close() return false end
                end
                f:close()
            end
        end
        sess:send(s.id, "", true)
        state.flush()
        return true
    end
    local body = res.body or ""
    if not head_only then h:set("content-length", #body) end
    sess:submit_response(s.id, status, flat(h), not head_only and #body > 0)
    if not head_only and #body > 0 then sess:send(s.id, body, true) end
    state.flush()
    return true
end

---Serves an HTTP/2 connection (TLS with ALPN h2, or h2c by prior
---knowledge, `initial` holding what was already read) until it ends.
function M.serve(server, conn, info, dispatch, entry, initial)
    local async = require("@std.async")
    local dates = require("@std.http.internal.dates")
    local limits, timeouts = server.limits, server.timeouts
    local sess = core.session("server", {max_header_bytes = limits.header_bytes, max_fields = limits.header_count,
                                         max_streams = MAX_STREAMS, window = 65535})
    local streams, active = {}, 0
    local state = {sess = sess, settings = server}
    local writing = false
    local write_failed = false
    local date_text, date_second
    function state.date()
        local now = os.time()
        if now ~= date_second then date_second, date_text = now, dates.format(now) end
        return date_text
    end
    local handle
    -- Writes what the session has to send (one writer at a time: the bytes
    -- of two flushes never interleave).
    local function flush_all()
        while true do
            local bytes, events = sess:pending()
            if not bytes then write_failed = true return end
            handle(events)
            if #bytes == 0 then return end
            if not conn:write(bytes, {timeout = timeouts.write}) then write_failed = true return end
        end
    end
    function state.flush()
        if writing or write_failed then return end
        writing = true
        -- (a task cancelled inside the write must not leave the flag set:
        -- every later flush of the connection would do nothing)
        local ok, err = pcall(flush_all)
        writing = false
        if not ok then error(err, 0) end
    end
    -- The connection's deadline (the sweep closes it past it): while no
    -- stream runs, `idle` from the moment the last one ended, never moved
    -- by frames that open none (PING, SETTINGS…); bytes that arrive then
    -- must make a request within the header timeout.
    local deadline, header_armed = time.monotonic() + timeouts.idle, false
    local function rearm()
        if active > 0 then
            deadline, header_armed = nil, false
        elseif not deadline then
            deadline, header_armed = time.monotonic() + timeouts.idle, false
        end
        if server.sweeping then entry.deadline = deadline end
    end
    -- What a stream left unread goes back to the connection's window.
    local function discard(s)
        local n = 0
        for i = s.head, s.tail do
            n = n + #s.queue[i]
            s.queue[i] = nil
        end
        s.head = s.tail + 1
        if n > 0 then sess:consume(s.id, n) end
    end
    local function finish(s)
        s.done = true
        active = active - 1
        -- A body the handler did not read: dropped, and the client told
        -- to stop sending it (NO_ERROR).
        if not s.ended and not s.closed then sess:rst(s.id, 0) end
        discard(s)
        rearm()
    end
    local function run_stream(s, request)
        local stream_info = {remote = info.remote, remote_port = info.remote_port, secure = info.secure,
                             listener = info.listener, settings = server, reader = s.reader}
        local ok, res = pcall(dispatch, request, stream_info)
        if ok and res then
            s.responding = true
            local sent, err = pcall(respond, state, s, request, res)
            if res.cleanup then for _, fn in ipairs(res.cleanup) do pcall(fn) end end
            if not sent and async.is_cancelled(err) then finish(s) error(err, 0) end
        elseif ok then
            sess:rst(s.id, 8)   -- dropped: CANCEL
        elseif not async.is_cancelled(res) then
            sess:rst(s.id, 2)
        end
        finish(s)
        pcall(state.flush)
        if not ok and async.is_cancelled(res) then error(res, 0) end
    end
    function handle(events)
        for _, e in ipairs(events or {}) do
            local kind, id = e[1], e[2]
            local s = streams[id]
            if kind == "headers" then
                if not s then
                    local request = request_of(e[3], info)
                    if not request then
                        sess:rst(id, 1)
                    elseif server.closing or active >= MAX_STREAMS then
                        -- REFUSED_STREAM: shutting down, or as many handlers
                        -- run as streams may be open (streams reset at once
                        -- still hold theirs until their task stops)
                        sess:rst(id, 7)
                    else
                        s = {id = id, queue = {}, head = 1, tail = 0, conn_state = state}
                        s.reader = setmetatable({stream = s, in_body = not e[4], received = true}, StreamReader)
                        streams[id] = s
                        active = active + 1
                        rearm()
                        s.task = async.spawn({detached = true}, run_stream, s, request)
                    end
                end
            elseif kind == "data" and s then
                s.tail = s.tail + 1
                s.queue[s.tail] = e[3]
                if s.done then discard(s) end
                wake(s)
            elseif kind == "end" and s then
                s.ended = true
                s.reader.in_body = s.head <= s.tail
                wake(s)
            elseif kind == "close" then
                if s then
                    s.closed = true
                    wake(s)
                    if s.window then s.window:set() end
                    streams[id] = nil
                    discard(s)
                    -- Reset before its response was made: the handler's
                    -- work is cancelled (rapid reset, CVE-2023-44487).
                    if not s.done and not s.responding and s.task then s.task:cancel("http2: the stream was reset") end
                end
            elseif kind == "goaway" then
                state.goaway = true
            end
        end
        -- A window may have opened: writers waiting for one look again.
        for _, other in pairs(streams) do
            if other.window then other.window:set() end
        end
    end
    local ok, err = pcall(function()
        if initial and #initial > 0 then
            local events, message = sess:feed(initial)
            if not events then error(message, 0) end
            handle(events)
        end
        state.flush()
        while not write_failed do
            if server.closing and not state.goaway_sent then
                state.goaway_sent = true
                sess:goaway(0)
                state.flush()
            end
            local want_read, want_write = sess:want()
            if not want_read and not want_write and active == 0 then break end
            rearm()
            entry.idle = active == 0
            local data = conn:read(65536)
            entry.idle = false
            if not data then break end
            if active == 0 and not header_armed then
                header_armed = true
                deadline = math.min(deadline, time.monotonic() + timeouts.header)
                if server.sweeping then entry.deadline = deadline end
            end
            local message, code
            local events
            events, message, code = sess:feed(data)
            if not events then break end
            handle(events)
            state.flush()
        end
    end)
    entry.deadline = nil
    -- Streams still running end with the connection.
    for _, s in pairs(streams) do
        s.closed = true
        wake(s)
        if s.window then s.window:set() end
    end
    if not ok then
        if async.is_cancelled(err) then error(err, 0) end
    end
end

-- Client ----------------------------------------------------------------------------

---A client's HTTP/2 connection.
---@class std.http.h2_client
local Client = {}
Client.__index = Client

---A client connection over `conn` (TLS with ALPN h2).
function M.client(conn, limits)
    local self = setmetatable({conn = conn, streams = {}, sess = core.session("client", {
        max_header_bytes = limits.head_bytes, max_fields = limits.fields, window = 1048576})}, Client)
    self:flush()
    return self
end

local function client_flush(self)
    while true do
        local bytes, events = self.sess:pending()
        if not bytes then self.dead = true return end
        self:handle(events)
        if #bytes == 0 then return end
        if not self.conn:write(bytes, {timeout = 30}) then self.dead = true return end
    end
end

function Client:flush()
    if self.writing or self.dead then return true end
    self.writing = true
    local ok, err = pcall(client_flush, self)
    self.writing = false
    if not ok then error(err, 0) end
    return not self.dead
end

local function wake_client(s)
    if s.signal then s.signal:set() end
end

function Client:handle(events)
    for _, e in ipairs(events or {}) do
        local kind, id = e[1], e[2]
        local s = self.streams[id]
        if kind == "headers" and s then
            local list = e[3]
            local status
            for i = 1, #list, 2 do if list[i] == ":status" then status = tonumber(list[i + 1]) end end
            if status and status >= 200 then
                local h = headers.new()
                for i = 1, #list, 2 do
                    if list[i]:sub(1, 1) ~= ":" then headers.append(h, list[i], list[i + 1]) end
                end
                s.response = {status = status, reason = "", version = "2", headers = h, keep_alive = true}
            end
            if e[4] then s.ended = true end
            wake_client(s)
        elseif kind == "data" and s then
            s.tail = s.tail + 1
            s.queue[s.tail] = e[3]
            wake_client(s)
        elseif kind == "end" and s then
            s.ended = true
            wake_client(s)
        elseif kind == "close" then
            if s then
                s.closed = true
                s.error_code = e[3]
                wake_client(s)
            end
        elseif kind == "goaway" then
            self.goaway = true
        end
    end
end

-- Reads from the connection until `done()` (one task reads at a time;
-- the others wait for their stream's signal, and take over when the
-- reader stops).
function Client:pump(s, done, deadline)
    local async = package.loaded["@std.async"]
    while not done() do
        if self.dead then return nil, "http2: the connection is closed", "closed" end
        local left = deadline and deadline - time.monotonic()
        if left and left <= 0 then return nil, "http2: timed out", "timeout" end
        if self.reading and async then
            if not s.signal then s.signal = async.event() end
            s.signal:clear()
            if left then async.timeout(left, function() s.signal:wait() end) else s.signal:wait() end
        else
            self.reading = true
            local ok, data, message, code = pcall(self.conn.read, self.conn, 65536, left and {timeout = left} or nil)
            self.reading = false
            if not ok then
                for _, other in pairs(self.streams) do wake_client(other) end
                error(data, 0)
            end
            -- Another stream's task may read now.
            for _, other in pairs(self.streams) do wake_client(other) end
            if not data then
                if code == "timeout" then return nil, message, code end
                self.dead = true
                for _, other in pairs(self.streams) do other.closed = true wake_client(other) end
                return nil, message or "http2: the connection is closed", code or "closed"
            end
            local events
            events, message, code = self.sess:feed(data)
            if not events then
                self.dead = true
                return nil, message, code
            end
            self:handle(events)
            self:flush()
        end
    end
    return true
end

-- A stream's response body, read like an HTTP/1 reader's (client.lua).
local Body = {}
Body.__index = Body

function Body:body(timeout)
    local s, c = self.stream, self.client
    local deadline = timeout and time.monotonic() + timeout
    local ok, message, code = c:pump(s, function() return s.head <= s.tail or s.ended or s.closed end, deadline)
    if not ok then return nil, message, code end
    if s.head <= s.tail then
        local piece = s.queue[s.head]
        s.queue[s.head] = nil
        s.head = s.head + 1
        c.sess:consume(s.id, #piece)
        c:flush()
        return piece
    end
    self.in_body = false
    if s.ended then
        c.streams[s.id] = nil
        return nil
    end
    self.failure = true
    return nil, "http2: the stream was reset", "reset"
end

function Body:pending() return false end

---Sends a request (`list`: its pseudo-headers and headers; `body` a
---string or nil) and waits for the response's head: a response table and
---a body reader, or nil, message, code.
function Client:request(list, body, deadline)
    if self.dead or self.goaway then return nil, "http2: the connection is closing", "closed" end
    local id, message, code = self.sess:submit_request(list, body)
    if not id then return nil, message, code end
    local s = {id = id, queue = {}, head = 1, tail = 0}
    self.streams[id] = s
    if not self:flush() then return nil, "http2: the connection is closed", "closed" end
    local ok
    ok, message, code = self:pump(s, function() return s.response ~= nil or s.closed end, deadline)
    if not ok then
        self.sess:rst(id, 8)
        self:flush()
        self.streams[id] = nil
        return nil, message, code
    end
    if not s.response then
        self.streams[id] = nil
        return nil, "http2: the server reset the stream", "reset"
    end
    local reader = setmetatable({stream = s, client = self, in_body = not (s.ended and s.head > s.tail),
                                 keep_alive = true, received = true}, Body)
    return s.response, reader
end

---Abandons a stream (a response closed before its end).
function Client:cancel(id)
    if self.streams[id] then
        self.streams[id] = nil
        self.sess:rst(id, 8)
        self:flush()
    end
end

function Client:close()
    self.dead = true
    self.conn:close()
end

return M
