-- HTTP/2 (docs/specs/std-http.md, "HTTP/2"): one app answered alike over
-- HTTP/1.1, h2 (TLS, ALPN), h2c (prior knowledge) and app:test; many
-- requests on one connection; bodies both ways; streams; errors.
local async = require("@std.async")
local client = require("@std.http.client")
local fs = require("@std.fs")
local http = require("@std.http")
local server = require("@std.http.server")
local test = require("@std.test")

local TLS = "tests/std/tls_data/"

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
    return port
end

local DIR = assert(fs.temp_dir())
test.after_all(function() fs.remove(DIR, {recursive = true}) end)
local BIG = ("0123456789abcdef"):rep(64 * 1024)   -- 1 MiB
assert(fs.write(DIR .. "/big.bin", BIG))

local function the_app()
    local app = server.app()
    app:get("/", function(c) return c:json({protocol = c:protocol(), host = c:hostname()}) end)
    app:post("/echo", function(c) return c:text(c:body()) end)
    app:get("/big", function(c) return c:send_file(DIR .. "/big.bin") end)
    app:get("/stream", function(c)
        return c:stream(function(write) for i = 1, 3 do write(("part %d;"):format(i)) end end)
    end)
    app:get("/slow/:n", function(c) async.sleep(0.05) return c:text(c:param("n")) end)
    app:get("/teapot", function() return http.error.new(418, "short and stout") end)
    app:get("/bug", function() error("boom") end)
    return app
end

-- Each way to reach the app: a base URL and a client.
local function ways()
    local plain = start(the_app())
    local secure = start(the_app(), {tls = {cert = TLS .. "server.pem", key = TLS .. "server.key"}})
    local h2c = start(the_app(), {http2 = "h2c"})
    return {
        {name = "HTTP/1.1", base = ("http://127.0.0.1:%d"):format(plain), client = client.new(), protocol = "HTTP/1.1"},
        {name = "h2", base = ("https://localhost:%d"):format(secure),
         client = client.new({tls = {ca = TLS .. "ca.pem"}}), protocol = "HTTP/2"},
        {name = "h2c", base = ("http://127.0.0.1:%d"):format(h2c), client = client.new({http2 = "h2c"}),
         protocol = "HTTP/2"},
        {name = "HTTP/1.1 to an h2c server", base = ("http://127.0.0.1:%d"):format(h2c), client = client.new(),
         protocol = "HTTP/1.1"},
    }
end

test("the same answers over every protocol", function()
    for _, way in ipairs(ways()) do
        local c, base = way.client, way.base
        local res = assert(c:fetch(base .. "/"))
        test.eq({res.status, res:json().protocol, res.version == "2"}, {200, way.protocol, way.protocol == "HTTP/2"},
                way.name)
        test.eq(assert(c:fetch(base .. "/echo", {method = "POST", body = "payload"})):body(), "payload", way.name)
        test.eq(assert(c:fetch(base .. "/echo", {method = "POST", body = BIG})):body() == BIG, true, way.name)
        res = assert(c:fetch(base .. "/big"))
        test.eq({res:body() == BIG, res.headers["content-length"]}, {true, tostring(#BIG)}, way.name)
        test.eq(assert(c:fetch(base .. "/stream")):body(), "part 1;part 2;part 3;", way.name)
        res = assert(c:fetch(base .. "/teapot"))
        test.eq({res.status, res:body()}, {418, "short and stout"}, way.name)
        test.eq(assert(c:fetch(base .. "/bug")).status, 500, way.name)
        test.eq(assert(c:fetch(base .. "/missing")).status, 404, way.name)
        res = assert(c:fetch(base .. "/big", {method = "HEAD"}))
        test.eq({res:body(), res.headers["content-length"]}, {"", tostring(#BIG)}, way.name)
        c:close()
    end
end)

test("many requests at once share one HTTP/2 connection", function()
    local port = start(the_app(), {tls = {cert = TLS .. "server.pem", key = TLS .. "server.key"}})
    local c = client.new({tls = {ca = TLS .. "ca.pem"}})
    local base = ("https://localhost:%d"):format(port)
    local started = os.clock()
    local tasks = {}
    for i = 1, 20 do
        tasks[i] = async.spawn(function() return assert(c:fetch(base .. "/slow/" .. i)):body() end)
    end
    for i = 1, 20 do test.eq(tasks[i]:wait(), tostring(i)) end
    local count = 0
    for _ in pairs(c.h2conns or {}) do count = count + 1 end
    test.eq(count, 1)
    assert(os.clock() - started < 5)
    c:close()
end)

test("ranges, SSE and a handler that fails mid-stream over HTTP/2", function()
    local app = the_app()
    app:get("/events", function(c)
        return c:sse(function(send) send({event = "tick", data = "1"}) send({data = "2"}) end)
    end)
    app:get("/broken", function(c)
        return c:stream(function(write) write("start;") error("gone") end)
    end)
    local port = start(app, {tls = {cert = TLS .. "server.pem", key = TLS .. "server.key"}})
    local c = client.new({tls = {ca = TLS .. "ca.pem"}})
    local base = ("https://localhost:%d"):format(port)
    local res = assert(c:fetch(base .. "/big", {headers = {range = "bytes=16-31"}}))
    test.eq({res.status, res:body()}, {206, BIG:sub(17, 32)})
    res = assert(c:fetch(base .. "/events", {stream = true}))
    local first, second = res:event(), res:event()
    test.eq({first.event, first.data, second.data}, {"tick", "1", "2"})
    res = assert(c:fetch(base .. "/broken", {stream = true}))
    test.eq(res:read(100), "start;")
    local piece, message = res:read(100)
    test.eq(piece, nil)
    assert(message, "a reset stream is an error")
    -- the connection still serves other streams
    test.eq(assert(c:fetch(base .. "/teapot")).status, 418)
    c:close()
end)

test("an app:test and a real HTTP/2 request agree", function()
    local app = the_app()
    local port = start(app, {tls = {cert = TLS .. "server.pem", key = TLS .. "server.key"}})
    local c = client.new({tls = {ca = TLS .. "ca.pem"}})
    local real = assert(c:fetch(("https://localhost:%d/teapot"):format(port)))
    local fake = app:test({path = "/teapot"})
    test.eq({real.status, real:body()}, {fake.status, fake:body()})
    c:close()
end)
