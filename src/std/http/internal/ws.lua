-- @std.http's WebSocket (RFC 6455, with permessage-deflate of RFC 7692):
-- the connection both sides share (frames, control frames, fragments,
-- limits, compression, closing) and the two handshakes. The byte work
-- (masking, UTF-8) is the native part (src/std/http/ws.c). Internal: the
-- API is app:websocket (@std.http.server) and client.websocket.

local core = require("@std.http.native.ws")
local crypto = require("@std.crypto")
local deflate = require("@std.compress.deflate")
local encoding = require("@std.encoding")
local random = require("@std.random")
local time = require("@std.time")

local M = {}

local GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
local CONTINUATION, TEXT, BINARY, CLOSE, PING, PONG = 0, 1, 2, 8, 9, 10
local TAIL = "\0\0\255\255"   -- what a sync flush ends with (RFC 7692 §7.2.1)

---The Sec-WebSocket-Accept of a Sec-WebSocket-Key.
function M.accept_key(key)
    return encoding.base64.encode(crypto.hash("sha1", key .. GUID, {raw = true}))
end

-- Close codes a peer may send (RFC 6455 §7.4).
local function valid_close_code(code)
    return (code >= 1000 and code <= 1003) or (code >= 1007 and code <= 1014) or (code >= 3000 and code <= 4999)
end

---A WebSocket connection.
---@class std.http.websocket
---@field protocol string? the subprotocol agreed on
---@field close_code integer? why the connection closed (1000: normally)
---@field close_reason string?
---@field closed boolean?
---@field package conn table
---@field package pending string
---@field package role "server"|"client"
---@field package max integer
---@field package deflate table?
---@field package compressor table?
---@field package decompressor table?
---@field package close_sent boolean?
---@field package write_timeout number
---@field package last_seen number
---@field package last_pong number?
local WS = {}
WS.__index = WS

local function u16(n) return string.char(math.floor(n / 256) % 256, n % 256) end
local function u64(n)
    local bytes = {}
    for i = 8, 1, -1 do
        bytes[i] = string.char(n % 256)
        n = math.floor(n / 256)
    end
    return table.concat(bytes)
end

-- Reads exactly `n` bytes: first what the handshake read past its end.
local function read_exact(self, n, timeout)
    if n == 0 then return "" end
    local pending = self.pending
    if #pending >= n then
        self.pending = pending:sub(n + 1)
        return pending:sub(1, n)
    end
    local opts = timeout and {timeout = timeout} or nil
    local more, message, code = self.conn:read_exact(n - #pending, opts)
    if not more then return nil, message, code end
    self.pending = ""
    return pending .. more
end

-- Writes one frame (the client masks it).
local function write_frame(self, opcode, payload, fin, rsv1)
    local first = (fin == false and 0 or 0x80) + (rsv1 and 0x40 or 0) + opcode
    local n = #payload
    local mask_bit = self.role == "client" and 0x80 or 0
    local head
    if n < 126 then
        head = string.char(first, mask_bit + n)
    elseif n < 65536 then
        head = string.char(first, mask_bit + 126) .. u16(n)
    else
        head = string.char(first, mask_bit + 127) .. u64(n)
    end
    if mask_bit ~= 0 then
        local key = random.bytes(4)
        head = head .. key
        payload = core.mask(payload, key)
    end
    return self.conn:write(head .. payload, {timeout = self.write_timeout})
end

-- Fails the connection: a close frame with `code`, then the end.
local function fail(self, code, message, err_code)
    if not self.close_sent then
        self.close_sent = true
        pcall(write_frame, self, CLOSE, u16(code) .. message:sub(1, 120))
    end
    self.closed = true
    self.close_code = self.close_code or code
    self.close_reason = self.close_reason or message
    self.conn:close()
    return nil, "websocket: " .. message, err_code or "invalid"
end

---Sends a message: text (UTF-8) by default, or `opts.binary`.
---@param data string
---@param opts? {binary?: boolean}
---@return true?
---@return string?
---@return string?
function WS:send(data, opts)
    if type(data) ~= "string" then error("bad argument #1 to 'send' (string expected)", 2) end
    if self.close_sent or self.closed then return nil, "websocket: the connection is closing", "closed" end
    local binary = opts and opts.binary
    if not binary and not core.utf8(data) then error("bad argument #1 to 'send' (text must be UTF-8; use {binary = true})", 2) end
    local opcode = binary and BINARY or TEXT
    if self.deflate and #data >= 32 then
        local stream = self.compressor
        if not stream or not self.deflate.own_takeover then stream = deflate.compressor() end
        self.compressor = stream
        local packed = assert(stream:write(data)) .. assert(stream:flush())
        if packed:sub(-4) == TAIL then packed = packed:sub(1, -5) end
        if not self.deflate.own_takeover then self.compressor = nil end
        return write_frame(self, opcode, packed, true, true)
    end
    return write_frame(self, opcode, data, true, false)
end

---Sends a ping (a pong comes back by itself).
---@param data? string at most 125 bytes
function WS:ping(data)
    data = data or ""
    if #data > 125 then error("bad argument #1 to 'ping' (at most 125 bytes)", 2) end
    if self.close_sent or self.closed then return nil, "websocket: the connection is closing", "closed" end
    return write_frame(self, PING, data)
end

-- Inflates a compressed message within the limit (in small pieces: a
-- small piece cannot inflate past about 1 MB at once).
local function inflate(self, payload)
    local stream = self.decompressor
    if not stream or not self.deflate.peer_takeover then stream = deflate.decompressor({max = false}) end
    self.decompressor = self.deflate.peer_takeover and stream or nil
    local out, size = {}, 0
    local data = payload .. TAIL
    for i = 1, #data, 1024 do
        local piece, message = stream:write(data:sub(i, i + 1023))
        if not piece then return nil, message, "invalid" end
        size = size + #piece
        if size > self.max then return nil, ("a message larger than %d bytes"):format(self.max), "too_long" end
        out[#out + 1] = piece
    end
    return table.concat(out)
end

local receive

---The next message: `data, "text"` or `data, "binary"`; or `nil, message,
---code` (`"closed"` once the peer closed: `ws.close_code` says how;
---`"timeout"`; `"too_long"`, `"invalid"` when the peer broke the
---protocol). Pings are answered and pongs taken here.
---@param opts? {timeout?: number}
---@return string?
---@return string?
---@return string?
function WS:receive(opts)
    self.receiving = true
    local ok, data, kind, code = pcall(receive, self, opts)
    self.receiving = false
    if not ok then error(data, 0) end
    return data, kind, code
end

function receive(self, opts)
    if self.closed then return nil, "websocket: the connection is closed", "closed" end
    local deadline = opts and opts.timeout and time.monotonic() + opts.timeout
    local function left()
        if not deadline then return nil end
        return math.max(0.001, deadline - time.monotonic())
    end
    local parts, kind, compressed, size = nil, nil, false, 0
    while true do
        local head, message, code = read_exact(self, 2, left())
        if not head then
            if code == "timeout" then return nil, message, code end
            self.closed = true
            self.close_code = self.close_code or 1006
            self.conn:close()
            return nil, "websocket: the connection was lost", "closed"
        end
        self.last_seen = time.monotonic()
        local b1, b2 = head:byte(1, 2)
        local fin, rsv1, opcode = b1 >= 0x80, (b1 % 0x80) >= 0x40, b1 % 16
        if (b1 % 0x40) >= 0x10 then return fail(self, 1002, "reserved bits set") end
        local masked, length = b2 >= 0x80, b2 % 0x80
        if (self.role == "server") ~= masked then
            return fail(self, 1002, self.role == "server" and "a client frame without a mask" or "a masked server frame")
        end
        if length == 126 then
            local ext = read_exact(self, 2, left())
            if not ext then return fail(self, 1006, "the connection was lost", "closed") end
            length = ext:byte(1) * 256 + ext:byte(2)
            if length < 126 then return fail(self, 1002, "a length not in its shortest form") end
        elseif length == 127 then
            local ext = read_exact(self, 8, left())
            if not ext then return fail(self, 1006, "the connection was lost", "closed") end
            if ext:byte(1) >= 0x80 then return fail(self, 1002, "a length past 2^63") end
            length = 0
            for i = 1, 8 do length = length * 256 + ext:byte(i) end
            if length < 65536 then return fail(self, 1002, "a length not in its shortest form") end
        end
        local control = opcode >= 8
        if control and (not fin or length > 125 or rsv1) then return fail(self, 1002, "a malformed control frame") end
        if not control and size + length > self.max then
            return fail(self, 1009, ("a message larger than %d bytes"):format(self.max), "too_long")
        end
        local key = masked and read_exact(self, 4, left())
        if masked and not key then return fail(self, 1006, "the connection was lost", "closed") end
        local payload = read_exact(self, length, left())
        if not payload then return fail(self, 1006, "the connection was lost", "closed") end
        if key then payload = core.mask(payload, key) end
        if opcode == PING then
            if not self.close_sent then write_frame(self, PONG, payload) end
        elseif opcode == PONG then
            self.last_pong = time.monotonic()
        elseif opcode == CLOSE then
            local close_code, reason = 1005, ""
            if #payload == 1 then return fail(self, 1002, "a close frame of one byte") end
            if #payload >= 2 then
                close_code = payload:byte(1) * 256 + payload:byte(2)
                reason = payload:sub(3)
                if not valid_close_code(close_code) then return fail(self, 1002, "an invalid close code") end
                if not core.utf8(reason) then return fail(self, 1007, "a close reason that is not UTF-8") end
            end
            self.close_code, self.close_reason = close_code, reason
            if not self.close_sent then
                self.close_sent = true
                pcall(write_frame, self, CLOSE, #payload >= 2 and u16(close_code) or "")
            end
            self.closed = true
            -- The server ends the TCP connection; a client lets it.
            if self.role == "server" then self.conn:close() else
                self.conn:read(1, {timeout = 1})
                self.conn:close()
            end
            return nil, "websocket: the peer closed the connection", "closed"
        elseif opcode == TEXT or opcode == BINARY then
            if parts then return fail(self, 1002, "a new message before the last one ended") end
            if rsv1 and not self.deflate then return fail(self, 1002, "a compressed frame without the extension") end
            parts, kind, compressed, size = {payload}, opcode == TEXT and "text" or "binary", rsv1, #payload
        elseif opcode == CONTINUATION then
            if not parts then return fail(self, 1002, "a continuation without a message") end
            if rsv1 then return fail(self, 1002, "a continuation with RSV1") end
            parts[#parts + 1] = payload
            size = size + #payload
        else
            return fail(self, 1002, ("an unknown opcode %d"):format(opcode))
        end
        if parts and fin and not control then
            local data = table.concat(parts)
            if compressed then
                local inflated, m, c = inflate(self, data)
                if not inflated then return fail(self, c == "too_long" and 1009 or 1007, m, c) end
                data = inflated
            end
            if kind == "text" and not core.utf8(data) then return fail(self, 1007, "a text message that is not UTF-8") end
            return data, kind
        end
    end
end

---The messages, until the connection closes (in the main code; in a task,
---call `ws:receive` by hand: Lua 5.1 cannot wait in a `for` iterator).
---@return fun(): string?, string?
function WS:messages()
    return function()
        local data, kind = self:receive()
        return data, kind
    end
end

---Closes the connection: a close frame with `code` (1000) and `reason`,
---then waits for the peer's (`timeout`, 5 s) and ends the connection.
---@param code? integer
---@param reason? string
---@param timeout? number
function WS:close(code, reason, timeout)
    code, reason = code or 1000, reason or ""
    if self.closed then return true end
    if not self.close_sent then
        self.close_sent = true
        if #reason > 123 then reason = reason:sub(1, 123) end
        write_frame(self, CLOSE, u16(code) .. reason)
    end
    -- The peer's close frame (messages still on the way are dropped).
    local deadline = time.monotonic() + (timeout or 5)
    local async = package.loaded["@std.async"]
    if self.receiving and async then
        -- Another task reads (a relay's other direction): it takes the
        -- peer's close frame; this one waits for it to.
        while self.receiving and not self.closed and time.monotonic() < deadline do async.sleep(0.02) end
    end
    while not self.closed and not self.receiving do
        local left = deadline - time.monotonic()
        if left <= 0 then break end
        local data, _, c = self:receive({timeout = left})
        if not data and c then break end
    end
    self.closed = true
    self.close_code = self.close_code or code
    self.conn:close()
    return true
end

---A connection over `conn` (after a handshake): `rest` is what was read
---past the handshake; `role` "server" or "client"; `opts.max` (message
---bytes), `opts.deflate` ({own_takeover, peer_takeover}), `opts.ping`.
function M.new(conn, rest, role, opts)
    local self = setmetatable({conn = conn, pending = rest or "", role = role, max = opts.max or (1024 * 1024),
                               deflate = opts.deflate, protocol = opts.protocol, write_timeout = opts.write_timeout or 30,
                               last_seen = time.monotonic()}, WS)
    if opts.ping and package.loaded["@std.async"] then
        local async = package.loaded["@std.async"]
        async.spawn({detached = true}, function()
            while not self.closed do
                async.sleep(opts.ping)
                if self.closed then return end
                -- No word from the peer for two intervals: it is gone. Only
                -- what receive reads tells: while nothing reads (a handler
                -- that only sends), a failed send is what says so.
                if not self.receiving then self.last_seen = time.monotonic() end
                if time.monotonic() - self.last_seen > 2 * opts.ping then
                    self.closed = true
                    self.close_code = 1006
                    self.conn:close()
                    return
                end
                if not self.close_sent then pcall(write_frame, self, PING, "") end
            end
        end)
    end
    return self
end

-- Handshakes ------------------------------------------------------------------------

-- The parameters of a permessage-deflate offer or answer, or nil when the
-- header has none.
local function deflate_params(header)
    for offer in (header or ""):gmatch("[^,]+") do
        local name = offer:match("^%s*([^;%s]+)")
        if name and name:lower() == "permessage-deflate" then
            local params = {}
            for key, value in offer:gmatch(";%s*([%w_]+)%s*=?%s*\"?([^;\"]*)\"?") do params[key:lower()] = value end
            return params
        end
    end
    return nil
end
M.deflate_params = deflate_params

local function has_token(header, token)
    for item in (header or ""):gmatch("[^,]+") do
        if item:match("^%s*(.-)%s*$"):lower() == token then return true end
    end
    return false
end
M.has_token = has_token

---The server's side: checks the request of `c` and answers 101; returns
---the connection, or nil and an HTTP error to answer with.
---@param c table a context
---@param opts table {protocols, origins, compress, max, ping}
function M.upgrade(c, opts)
    local http = require("@std.http")
    local request = c.request
    local h = request.headers
    if request.method ~= "GET" or request.version ~= "1.1" or not has_token(h.upgrade, "websocket")
        or not has_token(h.connection, "upgrade") then
        return nil, http.error.bad_request("a WebSocket handshake expected")
    end
    if h["sec-websocket-version"] ~= "13" then
        return nil, http.error.upgrade_required(nil, nil, {headers = {["Sec-WebSocket-Version"] = "13"}})
    end
    local key = h["sec-websocket-key"]
    local decoded = key and encoding.base64.decode(key)
    if not decoded or #decoded ~= 16 then return nil, http.error.bad_request("a malformed Sec-WebSocket-Key") end
    -- Cross-site WebSocket hijacking: a browser's Origin must be allowed.
    local origin = h.origin
    if origin then
        local allowed = opts.origins
        local ok
        if allowed == "*" then
            ok = true
        elseif type(allowed) == "function" then
            ok = allowed(origin) == true
        elseif type(allowed) == "table" then
            for _, o in ipairs(allowed) do if o:lower() == origin:lower() then ok = true end end
        else
            ok = origin:lower() == c:base_url():lower()
        end
        if not ok then return nil, http.error.forbidden("origin not allowed") end
    end
    local protocol
    if opts.protocols then
        local asked = {}
        for item in (h["sec-websocket-protocol"] or ""):gmatch("[^,%s]+") do asked[item] = true end
        for _, p in ipairs(opts.protocols) do
            if asked[p] then protocol = p break end
        end
    end
    local lines = {"HTTP/1.1 101 Switching Protocols", "Upgrade: websocket", "Connection: Upgrade",
                   "Sec-WebSocket-Accept: " .. M.accept_key(key)}
    if protocol then lines[#lines + 1] = "Sec-WebSocket-Protocol: " .. protocol end
    local agreed
    if opts.compress then
        local params = deflate_params(h["sec-websocket-extensions"])
        -- Window sizes other than 32 KB cannot be kept: such an offer is declined.
        if params and (params.server_max_window_bits == nil or params.server_max_window_bits == "15") then
            agreed = {own_takeover = params.server_no_context_takeover == nil,
                      peer_takeover = params.client_no_context_takeover == nil}
            local answer = "permessage-deflate"
            if params.client_no_context_takeover then answer = answer .. "; client_no_context_takeover" end
            if params.server_no_context_takeover then answer = answer .. "; server_no_context_takeover" end
            lines[#lines + 1] = "Sec-WebSocket-Extensions: " .. answer
        end
    end
    local conn, info = c._info.conn, c._info
    local ok, message, code = conn:write(table.concat(lines, "\r\n") .. "\r\n\r\n",
                                         {timeout = info.settings and info.settings.timeouts.write or 10})
    if not ok then return nil, nil, message, code end
    return M.new(conn, info.reader:rest(), "server", {max = opts.max, deflate = agreed, protocol = protocol,
                                                      ping = opts.ping, write_timeout = opts.write_timeout})
end

return M
