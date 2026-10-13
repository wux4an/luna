-- WebSocket (docs/specs/std-http.md, "WebSocket"): app:websocket and
-- client.websocket together, and raw frames for what a well-behaved peer
-- never sends (RFC 6455's failure cases, limits, compression bombs).
local async = require("@std.async")
local client = require("@std.http.client")
local http = require("@std.http")
local net = require("@std.net")
local server = require("@std.http.server")
local test = require("@std.test")

local running = {}
test.after_each(function()
    for _, stop in ipairs(running) do stop() end
    running = {}
end)

local function start(app, opts)
    local ready, port = async.event(), nil
    app:on("listen", function(info) port = info.addresses[1].port ready:set() end)
    local task = async.spawn(function() assert(app:listen("127.0.0.1:0", opts)) end)
    ready:wait()
    running[#running + 1] = function() app:shutdown(1) task:wait() end
    return ("ws://127.0.0.1:%d"):format(port), port
end

local function echo_app(opts)
    local app = server.app()
    app:websocket("/echo", function(ws)
        while true do
            local data, kind = ws:receive()
            if not data then return end
            ws:send(data, {binary = kind == "binary"})
        end
    end, opts)
    return app
end

test.describe("conversations", function()
    test("text and binary echo, large and empty messages, a clean close", function()
        local base = start(echo_app())
        local ws = assert(client.websocket(base .. "/echo"))
        assert(ws:send("hello"))
        test.eq({ws:receive({timeout = 5})}, {"hello", "text"})
        assert(ws:send("\0\1\2\255", {binary = true}))
        test.eq({ws:receive({timeout = 5})}, {"\0\1\2\255", "binary"})
        local big = ("x"):rep(200000)
        assert(ws:send(big))
        test.eq(#(ws:receive({timeout = 5})), 200000)
        assert(ws:send(""))
        test.eq(ws:receive({timeout = 5}), "")
        assert(ws:close(1000, "bye"))
        test.eq(ws.close_code, 1000)
    end)

    test("the server closes: the client sees its code and reason", function()
        local app = server.app()
        app:websocket("/bye", function(ws) ws:close(4001, "done here") end)
        local base = start(app)
        local ws = assert(client.websocket(base .. "/bye"))
        local data, _, code = ws:receive({timeout = 5})
        test.eq({data, code, ws.close_code, ws.close_reason}, {nil, "closed", 4001, "done here"})
    end)

    test("subprotocols and the route's middlewares", function()
        local app = server.app()
        app:use(function(c, next)
            if c:query("token") ~= "ok" then return http.error.unauthorized() end
            return next()
        end)
        app:websocket("/p", function(ws) ws:send(ws.protocol or "none") ws:close() end, {protocols = {"v2", "v1"}})
        local base = start(app)
        local ws = assert(client.websocket(base .. "/p?token=ok", {protocols = {"v1", "v2"}}))
        test.eq({ws.protocol, (ws:receive({timeout = 5}))}, {"v2", "v2"})
        local _, message, code = client.websocket(base .. "/p")
        test.eq(code, "refused")
        assert(message:find("401", 1, true), message)
    end)

    test("compression both ways, with context takeover, and a bomb refused", function()
        local base = start(echo_app({compress = true, max = 100000}))
        local ws = assert(client.websocket(base .. "/echo", {compress = true}))
        for i = 1, 5 do
            local text = ("repeat me %d "):format(i):rep(500)
            assert(ws:send(text))
            test.eq(ws:receive({timeout = 5}), text)
        end
        -- a message that inflates past the limit
        local bomb = ("a"):rep(1000000)
        assert(ws:send(bomb))
        local _, _, code = ws:receive({timeout = 5})
        test.eq({code, ws.close_code}, {"closed", 1009})
    end)

    test("origins: only this server's by default; a list or * when asked", function()
        local base = start(echo_app())
        local _, message = client.websocket(base .. "/echo", {origin = "https://evil.example"})
        assert(message:find("403", 1, true), message)
        assert(client.websocket(base .. "/echo", {origin = base:gsub("^ws", "http")}))
        local open = start(echo_app({origins = {"https://app.example"}}))
        assert(client.websocket(open .. "/echo", {origin = "https://app.example"}))
    end)

    test("pings: answered by the peer; a silent peer is dropped", function()
        local base, port = start(echo_app({ping = 0.1}))
        local ws = assert(client.websocket(base .. "/echo"))
        assert(ws:ping("are you there"))
        assert(ws:send("still here"))
        test.eq(ws:receive({timeout = 5}), "still here")
        -- a raw client that completes the handshake and then says nothing
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        conn:write("GET /echo HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                   .. "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
        local head = conn:read_line({timeout = 5})
        test.eq(head, "HTTP/1.1 101 Switching Protocols")
        local started = os.clock()
        conn:read_all({timeout = 5})   -- pings, then the end once two intervals pass without a word
        assert(os.clock() - started < 2)
        conn:close()
        ws:close()
    end)

    test("a handler that only sends keeps a live peer past the ping intervals", function()
        local app = server.app()
        app:websocket("/feed", function(ws)
            for i = 1, 8 do
                if not ws:send("tick " .. i) then return end
                async.sleep(0.1)
            end
            ws:close()
        end, {ping = 0.1})
        local base = start(app)
        local ws = assert(client.websocket(base .. "/feed"))
        local got = {}
        while true do
            local data = ws:receive({timeout = 5})
            if not data then break end
            got[#got + 1] = data
        end
        test.eq({#got, ws.close_code}, {8, 1000})
    end)

    test("both sides of a relay close cleanly (one reads while the other closes)", function()
        local mw = require("@std.http.middleware")
        local backend = server.app()
        backend:websocket("/bye", function(ws) ws:send("only this") ws:close(1000, "done") end, {origins = "*"})
        local front = server.app()
        front:use(mw.proxy({targets = {(start(backend):gsub("^ws", "http"))}}))
        local ws = assert(client.websocket(start(front) .. "/bye"))
        test.eq(ws:receive({timeout = 5}), "only this")
        local data, _, code = ws:receive({timeout = 5})
        test.eq({data, code, ws.close_code}, {nil, "closed", 1000})
    end)
end)

-- A raw client: the handshake, then frames written by hand.
local function raw(port)
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write("GET /echo HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
               .. "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
    local lines = {}
    while true do
        local line = assert(conn:read_line({timeout = 5}))
        if line == "" then break end
        lines[#lines + 1] = line
    end
    return conn, lines
end

local bit = require("@std.bit")

-- A client frame: masked with a fixed key (payloads under 126 bytes).
local function masked(first, payload)
    local key = "\1\2\3\4"
    local out = {}
    for i = 1, #payload do
        out[i] = string.char(bit.bxor(payload:byte(i), key:byte((i - 1) % 4 + 1)))
    end
    return string.char(first, 0x80 + #payload) .. key .. table.concat(out)
end

-- The close code the server sends after `frames`.
local function close_code(port, frames)
    local conn = raw(port)
    conn:write(frames)
    local data = conn:read_all({timeout = 5}) or ""
    conn:close()
    local at = data:find("\136", 1, true)   -- a close frame (0x88)
    if not at then return nil end
    local payload = data:sub(at + 2)
    return payload:byte(1) * 256 + payload:byte(2)
end

test.describe("protocol failures", function()
    test("the handshake's accept key (RFC 6455's example)", function()
        local _, port = start(echo_app())
        local conn, lines = raw(port)
        test.eq(lines[1], "HTTP/1.1 101 Switching Protocols")
        local found
        for _, l in ipairs(lines) do
            if l:find("^Sec%-WebSocket%-Accept: ") then found = l:match(": (.*)$") end
        end
        test.eq(found, "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
        conn:close()
    end)

    test("a bad version is 426; a bad key 400", function()
        local _, port = start(echo_app())
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        conn:write("GET /echo HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                   .. "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 8\r\n\r\n")
        test.eq(conn:read_line({timeout = 5}), "HTTP/1.1 426 Upgrade Required")
        conn:close()
        conn = assert(net.tcp.connect("127.0.0.1", port))
        conn:write("GET /echo HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                   .. "Sec-WebSocket-Key: short\r\nSec-WebSocket-Version: 13\r\n\r\n")
        test.eq(conn:read_line({timeout = 5}), "HTTP/1.1 400 Bad Request")
        conn:close()
    end)

    test("an unmasked frame, reserved bits, an unknown opcode, a long ping: 1002", function()
        local _, port = start(echo_app())
        test.eq(close_code(port, "\129\2hi"), 1002)
        test.eq(close_code(port, masked(0xA1, "hi")), 1002)
        test.eq(close_code(port, masked(0x83, "hi")), 1002)
        test.eq(close_code(port, masked(0x09, "ping")), 1002)   -- a fragmented ping
    end)

    test("text that is not UTF-8: 1007; a continuation without a message: 1002", function()
        local _, port = start(echo_app())
        test.eq(close_code(port, masked(0x81, "\255\254")), 1007)
        test.eq(close_code(port, masked(0x80, "orphan")), 1002)
    end)

    test("a message past the limit: 1009, before its bytes are kept", function()
        local _, port = start(echo_app({max = 10}))
        test.eq(close_code(port, masked(0x81, ("x"):rep(50))), 1009)
    end)

    test("fragments are joined; control frames may come between them", function()
        local _, port = start(echo_app())
        local conn = raw(port)
        conn:write(masked(0x01, "hel") .. masked(0x89, "p") .. masked(0x80, "lo"))
        local data = conn:read(64, {timeout = 5})
        -- a pong (0x8A) for the ping, then the echoed message
        assert(data:find("\138\1p", 1, true), "the ping is answered")
        local all = data .. (conn:read(64, {timeout = 1}) or "")
        assert(all:find("\129\5hello", 1, true), "the message comes back whole")
        conn:close()
    end)
end)

test.describe("through the proxy middleware", function()
    test("a WebSocket is relayed both ways, with its subprotocol", function()
        local mw = require("@std.http.middleware")
        local backend = server.app()
        backend:websocket("/chat", function(ws)
            local data = ws:receive()
            ws:send("backend got " .. tostring(data) .. " over " .. tostring(ws.protocol))
            ws:close()
        end, {protocols = {"chat.v1"}, origins = "*"})
        local target = start(backend):gsub("^ws", "http")
        local front = server.app()
        front:use(mw.proxy({targets = {target}}))
        local base = start(front)
        local ws = assert(client.websocket(base .. "/chat", {protocols = {"chat.v1"}}))
        test.eq(ws.protocol, "chat.v1")
        assert(ws:send("hi"))
        test.eq(ws:receive({timeout = 5}), "backend got hi over chat.v1")
        ws:close()
    end)
end)
