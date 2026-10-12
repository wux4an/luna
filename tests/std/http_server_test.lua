-- @std.http.server (docs/specs/std-http.md, "Server" and "Guarantees of a
-- server"): listening, routing answers, limits, timeouts, the graceful
-- shutdown, errors; through @std.http.client and through raw sockets for
-- what a well-behaved client never sends.
local async = require("@std.async")
local client = require("@std.http.client")
local http = require("@std.http")
local net = require("@std.net")
local server = require("@std.http.server")
local test = require("@std.test")
local time = require("@std.time")

local TLS = "tests/std/tls_data/"

-- Apps of the current test, shut down after it.
local running = {}
test.after_each(function()
    for _, stop in ipairs(running) do stop() end
    running = {}
end)

-- Serves `app` on a free loopback port: its base URL and port.
local function start(app, opts, addr)
    local ready, port = async.event(), nil
    app:on("listen", function(info)
        port = info.addresses[1].port
        ready:set()
    end)
    local failure
    local task = async.spawn(function()
        local ok, message = app:listen(addr or "127.0.0.1:0", opts)
        if not ok then failure = message ready:set() end
    end)
    ready:wait()
    assert(not failure, failure)
    running[#running + 1] = function()
        app:shutdown(1)
        task:wait()
    end
    return ("http://127.0.0.1:%d"):format(port), port
end

-- A raw connection: sends `data`, returns everything until the server
-- closes (or `timeout`).
local function raw(port, data, timeout)
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    if data then conn:write(data) end
    local out = conn:read_all({timeout = timeout or 5})
    conn:close()
    return out
end

local function hello()
    local app = server.app()
    app:get("/", function(c) return c:text("hello, luna") end)
    app:post("/echo", function(c) return c:text("posted") end)
    app:get("/json", function(c) return c:status(201):json({ok = true}) end)
    return app
end

test.describe("serving", function()
    test("a request and its answer; Date, Content-Length, Content-Type", function()
        local base = start(hello())
        local res = assert(client.fetch(base .. "/"))
        test.eq({res.status, res:body(), res.headers["content-type"], res.headers["content-length"]},
                {200, "hello, luna", "text/plain; charset=utf-8", "11"})
        assert(res.headers.date:find("GMT$"), res.headers.date)
        test.eq(res.headers.server, nil)
        res = assert(client.fetch(base .. "/json"))
        test.eq({res.status, res:json()}, {201, {ok = true}})
    end)

    test("keep-alive: many requests on one connection, pipelined too", function()
        local _, port = start(hello())
        local out = raw(port, ("GET / HTTP/1.1\r\nHost: x\r\n\r\n"):rep(3)
                              .. "GET / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
        local _, count = out:gsub("hello, luna", "")
        test.eq(count, 4)
    end)

    test("404, 405 with Allow, OPTIONS, HEAD", function()
        local base, port = start(hello())
        test.eq(assert(client.fetch(base .. "/missing")).status, 404)
        local res = assert(client.fetch(base .. "/echo"))
        test.eq({res.status, res.headers.allow}, {405, "POST"})
        res = assert(client.fetch(base .. "/", {method = "OPTIONS"}))
        test.eq({res.status, res.headers.allow}, {204, "GET, HEAD"})
        res = assert(client.fetch(base .. "/", {method = "HEAD"}))
        test.eq({res.status, res:body(), res.headers["content-length"]}, {200, "", "11"})
        local out = raw(port, "HEAD / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
        test.eq(out:find("hello", 1, true), nil)
    end)

    test("errors: HTTP errors in JSON or text, bugs as a bare 500, a missing return", function()
        local app = server.app()
        app:get("/teapot", function() return http.error.new(418, "short and stout") end)
        app:get("/raised", function() error(http.error.forbidden("admins only")) end)
        app:get("/bug", function() local t = nil return t.x end)
        app:get("/forgot", function(c) c:text("oops") end)
        local base = start(app)
        local res = assert(client.fetch(base .. "/teapot"))
        test.eq({res.status, res:body()}, {418, "short and stout"})
        res = assert(client.fetch(base .. "/raised", {headers = {Accept = "application/json"}}))
        test.eq({res.status, res:json()}, {403, {error = "admins only"}})
        res = assert(client.fetch(base .. "/bug"))
        test.eq({res.status, res:body()}, {500, "Internal Server Error"})
        test.eq(assert(client.fetch(base .. "/forgot")).status, 500)
    end)

    test("on_error decides; one that fails is a bare 500", function()
        local app = server.app()
        app:get("/x", function() return http.error.not_found("nope") end)
        app:on_error(function(c, err) return c:status(err.status):json({oops = err.message}) end)
        local base = start(app)
        test.eq(assert(client.fetch(base .. "/x")):json(), {oops = "nope"})
        test.eq(assert(client.fetch(base .. "/missing")):json(), {oops = "Not Found"})
        local broken = server.app()
        broken:get("/", function() return http.error.bad_request() end)
        broken:on_error(function() error("broken handler") end)
        test.eq(assert(client.fetch(start(broken) .. "/")).status, 500)
    end)

    test("over TLS and on a Unix socket", function()
        local base = start(hello(), {tls = {cert = TLS .. "server.pem", key = TLS .. "server.key"}})
        base = base:gsub("^http://127%.0%.0%.1", "https://localhost")
        test.eq(assert(client.fetch(base .. "/", {tls = {ca = TLS .. "ca.pem"}})):body(), "hello, luna")
        local fs = require("@std.fs")
        local dir = assert(fs.temp_dir())
        local app = hello()
        local ready = async.event()
        app:on("listen", function() ready:set() end)
        local task = async.spawn(function() assert(app:listen("unix:" .. dir .. "/s.sock")) end)
        ready:wait()
        local c = client.new({unix = dir .. "/s.sock"})
        test.eq(assert(c:fetch("http://localhost/")):body(), "hello, luna")
        app:shutdown(1)
        task:wait()
        fs.remove(dir, {recursive = true})
    end)

    test("an address in use is an error; bad options raise", function()
        local _, port = start(hello())
        local ok, _, code = hello():listen(("127.0.0.1:%d"):format(port))
        test.eq({ok, code}, {nil, "address_in_use"})
        test.raises(function() hello():listen("nowhere") end, "an address expected")
        test.raises(function() hello():listen(":0", {timeouts = {header = -1}}) end, "timeouts.header")
        test.raises(function() hello():listen(":0", {colour = 1}) end, "unknown option 'colour'")
    end)
end)

test.describe("limits", function()
    test("a long target is 414, long headers 431, a malformed request 400; the connection closes", function()
        local _, port = start(hello(), {limits = {url_bytes = 100, header_bytes = 1000}})
        test.eq(raw(port, "GET /" .. ("a"):rep(200) .. " HTTP/1.1\r\nHost: x\r\n\r\n"):match("^HTTP/1.1 (%d+)"), "414")
        test.eq(raw(port, "GET / HTTP/1.1\r\nX: " .. ("v"):rep(2000) .. "\r\n\r\n"):match("^HTTP/1.1 (%d+)"), "431")
        test.eq(raw(port, "POST / HTTP/1.1\r\nContent-Length: 4\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n")
                    :match("^HTTP/1.1 (%d+)"), "400")
        test.eq(raw(port, "GET / HTTP/1.1\r\nHost: x\r\nExpect: tea\r\n\r\n"):match("^HTTP/1.1 (%d+)"), "417")
    end)

    test("max_connections: the next waits for a place", function()
        local app = server.app()
        app:get("/slow", function(c) async.sleep(0.3) return c:text("done") end)
        local base = start(app, {max_connections = 1})
        local started = time.monotonic()
        -- (Connection: close: an idle keep-alive connection holds its place)
        local close = {headers = {Connection = "close"}}
        local a, b = async.all(function() return client.fetch(base .. "/slow", close) end,
                               function() return client.fetch(base .. "/slow", close) end)
        test.eq({a:body(), b:body()}, {"done", "done"})
        assert(time.monotonic() - started >= 0.55, "the two requests went one after the other")
    end)
end)

test.describe("timeouts", function()
    test("a client that trickles its head is closed when the header timeout ends", function()
        local _, port = start(hello(), {timeouts = {header = 0.3}})
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        local started = time.monotonic()
        conn:write("GET / HTTP/1.1\r\n")
        for _ = 1, 10 do
            async.sleep(0.05)
            if not conn:write("X: y\r\n") then break end
        end
        local out = conn:read_all({timeout = 3})
        test.eq(out, "")
        assert(time.monotonic() - started < 1.5)
        conn:close()
    end)

    test("an idle connection is closed after the idle timeout", function()
        local _, port = start(hello(), {timeouts = {idle = 0.2}})
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        conn:write("GET / HTTP/1.1\r\nHost: x\r\n\r\n")
        local started = time.monotonic()
        local out = conn:read_all({timeout = 3})
        assert(out:find("hello, luna", 1, true))
        assert(time.monotonic() - started < 1.5)
        conn:close()
    end)
end)

test.describe("shutdown", function()
    test("a running request finishes; idle connections and listen end", function()
        local app = server.app()
        app:get("/slow", function(c) async.sleep(0.3) return c:text("finished") end)
        local base, port = start(app)
        local idle = assert(net.tcp.connect("127.0.0.1", port))
        local pending = async.spawn(function() return client.fetch(base .. "/slow") end)
        async.sleep(0.1)
        local stopped = async.spawn(function() app:shutdown(5) end)
        local res = assert(pending:wait())
        test.eq(res:body(), "finished")
        stopped:wait()
        test.eq(idle:read(1, {timeout = 2}), nil)
        idle:close()
        test.eq(select(3, client.fetch(base .. "/slow")), "refused")
    end)
end)
