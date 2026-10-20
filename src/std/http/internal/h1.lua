-- @std.http's HTTP/1.x on the wire (docs/specs/std-http.md, "HTTP/1.x on
-- the wire"): a reader of messages over a connection (anything with
-- `read(n, opts)`: a @std.net or @std.tls connection, or a memory pipe),
-- driving the native parser (src/std/http/h1.c), and the writing of heads
-- and chunks. Internal.

local core = require("@std.http.native.h1")
local headers = require("@std.http.internal.headers")
local time = require("@std.time")

local M = {}

local READ = 65536

---@class std.http.h1_reader
---@field conn table
---@field parser any llhttp's parser (the core's h1 part)
---@field data string
---@field pos integer
---@field queue string[]
---@field qhead integer
---@field qtail integer
---@field in_body boolean
---@field failure table?
---@field keep_alive boolean?
---@field trailers std.http.headers?
---@field upgraded boolean?
---@field received boolean?
---@field on_first_byte fun()?
local Reader = {}
Reader.__index = Reader

-- Reads more from the connection within `deadline` (monotonic seconds, or
-- nil): true, or nil at the end, or nil, message, code.
local function fill(self, deadline)
    local opts
    if deadline then
        local left = deadline - time.monotonic()
        if left <= 0 then return nil, "http: the peer was too slow", "timeout" end
        opts = {timeout = left}
    end
    local data, message, code = self.conn:read(READ, opts)
    if not data then
        if message then return nil, message, code end
        return nil
    end
    if not self.received and self.on_first_byte then self.on_first_byte() end
    self.received = true
    if self.pos > #self.data then
        self.data, self.pos = data, 1
    else
        self.data, self.pos = self.data:sub(self.pos) .. data, 1
    end
    return true
end

-- Adds a body list's pieces to the queue.
local function queue(self, body)
    if body then
        local q, n = self.queue, self.qtail
        for i = 1, #body do
            n = n + 1
            q[n] = body[i]
        end
        self.qtail = n
    end
end

local function wrap_head(head)
    head.headers = headers.wrap(head.headers)
    return head
end

local function failed(self, message, code, kind)
    self.failure = {message, code, kind}
    return nil, message, code, kind
end

---The next message's head: a table (`method`, `target` or `status`,
---`reason`; `version`, `headers`, `keep_alive`, `chunked`,
---`content_length`, `upgrade`, `complete`), or `nil` when the connection
---ended cleanly before it, or `nil, message, code, kind`. `timeout`
---bounds the whole head (slow clients); with `idle`, the wait for its
---first byte has that limit instead, and `timeout` starts with it.
---@param timeout? number
---@param idle? number
function Reader:head(timeout, idle)
    if self.failure then return nil, self.failure[1], self.failure[2], self.failure[3] end
    local started = self.pos <= #self.data
    -- Whether any byte of this message arrived (a request on a stale
    -- keep-alive connection is sent again only when none did).
    self.received = started
    if idle and not started then
        local ok, message, code = fill(self, time.monotonic() + idle)
        if not ok then
            if message then return failed(self, message, code, code) end
            return nil
        end
        started = true
    end
    local deadline = timeout and time.monotonic() + timeout
    while true do
        if self.pos > #self.data then
            local ok, message, code = fill(self, deadline)
            if not ok then
                if message then return failed(self, message, code, code) end
                if not started then return nil end
                return failed(self, "http: the connection ended inside a head", "closed", "closed")
            end
            started = true
        end
        local next, event, value, body, keep_alive = self.parser:feed(self.data, self.pos)
        if not next then return failed(self, event, value, body) end
        self.pos = next
        if body then
            -- No body comes before a head: a parser that gave one is wrong,
            -- and nothing is kept outside the limits.
            return failed(self, "http: a body before its head", "invalid", "invalid")
        end
        if event == "head" or event == "upgrade" then
            self.in_body = not value.complete
            if value.complete then self.keep_alive = keep_alive end
            if event == "upgrade" or (value.upgrade and value.complete) then
                self.upgraded = true
                self.keep_alive = false
            end
            return wrap_head(value)
        end
        -- "more": a head that is still arriving.
    end
end

---The next piece of the body, or `nil` at its end (then `reader.trailers`
---and `reader.keep_alive` are set), or `nil, message, code`. `timeout`
---bounds one wait.
---@param timeout? number
function Reader:body(timeout)
    if self.failure then return nil, self.failure[1], self.failure[2] end
    local q = self.queue
    while true do
        -- (an explicit tail: a list with holes at its start has no reliable #)
        if self.qhead <= self.qtail then
            local piece = q[self.qhead]
            q[self.qhead] = nil
            self.qhead = self.qhead + 1
            if self.qhead > self.qtail then self.queue, self.qhead, self.qtail = {}, 1, 0 end
            return piece
        end
        if not self.in_body then return nil end
        if self.pos > #self.data then
            local ok, message, code = fill(self, timeout and time.monotonic() + timeout)
            if not ok then
                if message then return failed(self, message, code, code) end
                local event, trailers, _, keep_alive = self.parser:finish()
                if event == "end" then
                    self.in_body, self.keep_alive = false, keep_alive
                    self.trailers = wrap_head({headers = trailers}).headers
                    return nil
                end
                return failed(self, "http: the connection ended inside a body", "closed", "closed")
            end
        end
        local next, event, value, body, keep_alive = self.parser:feed(self.data, self.pos)
        if not next then return failed(self, event, value, body) end
        self.pos = next
        queue(self, body)
        q = self.queue
        if event == "end" then
            self.in_body, self.keep_alive = false, keep_alive
            self.trailers = wrap_head({headers = value}).headers
        end
    end
end

---Whether bytes past the last message are already here (a connection
---whose peer sent more than it said is not reused).
---@return boolean
function Reader:pending()
    return self.pos <= #self.data or self.qhead <= self.qtail
end

---What was read past the last message (after an upgrade: the new
---protocol's first bytes).
---@return string
function Reader:rest()
    local rest = self.data:sub(self.pos)
    self.data, self.pos = "", 1
    return rest
end

---The next response answers a HEAD request: it has no body.
function Reader:skip_body()
    self.parser:skip_body()
end

---A reader of requests or responses on `conn`. Limits: `head_bytes`
---(start line and headers), `url_bytes`, `fields` (header count).
---@param conn table
---@param kind "request"|"response"
---@param limits {head_bytes: integer, url_bytes?: integer, fields: integer}
---@return std.http.h1_reader
function M.reader(conn, kind, limits)
    return setmetatable({conn = conn, parser = core.parser(kind, limits), data = "", pos = 1, queue = {}, qhead = 1, qtail = 0,
                         in_body = false}, Reader)
end

-- Writing ----------------------------------------------------------------------------

local function head_lines(out, h)
    local names, values, k = h._names, h._values, #out
    for i = 1, h._n do
        out[k + 1], out[k + 2], out[k + 3], out[k + 4] = names[i], ": ", values[i], "\r\n"
        k = k + 4
    end
    out[k + 1] = "\r\n"
    return table.concat(out)
end

---A response's head: `"HTTP/1.1 200 OK\r\n…\r\n\r\n"`.
---@param status integer
---@param reason string
---@param h std.http.headers
---@return string
function M.response_head(status, reason, h)
    return head_lines({"HTTP/1.1 ", status, " ", reason, "\r\n"}, h)
end

---A request's head.
---@param method string
---@param target string
---@param h std.http.headers
---@return string
function M.request_head(method, target, h)
    return head_lines({method, " ", target, " HTTP/1.1\r\n"}, h)
end

---A chunk of a chunked body (never empty: that ends the body).
---@param data string
---@return string
function M.chunk(data)
    return ("%x\r\n"):format(#data) .. data .. "\r\n"
end

---The end of a chunked body, with its trailers.
---@param trailers? std.http.headers
---@return string
function M.last_chunk(trailers)
    if not trailers then return "0\r\n\r\n" end
    return head_lines({"0\r\n"}, trailers)
end

M.version = core.version

return M
