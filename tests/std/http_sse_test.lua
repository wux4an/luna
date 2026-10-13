-- Server-sent events (docs/specs/std-http.md, "WebSocket and server-sent
-- events"): c:sse on the server, res:event() on the client, and the
-- format's corners (multi-line data, ids, retry, comments, pings).
local async = require("@std.async")
local client = require("@std.http.client")
local mw = require("@std.http.middleware")
local net = require("@std.net")
local server = require("@std.http.server")
local test = require("@std.test")

local running = {}
test.after_each(function()
    for _, stop in ipairs(running) do stop() end
    running = {}
end)

local function start(app)
    local ready, port = async.event(), nil
    app:on("listen", function(info) port = info.addresses[1].port ready:set() end)
    local task = async.spawn(function() assert(app:listen("127.0.0.1:0")) end)
    ready:wait()
    running[#running + 1] = function() app:shutdown(1) task:wait() end
    return ("http://127.0.0.1:%d"):format(port), port
end

test.describe("events", function()
    test("a stream of events, read one by one", function()
        local app = server.app()
        app:get("/events", function(c)
            return c:sse(function(send)
                send("plain")
                send({event = "tick", id = "1", data = "line one\nline two"})
                send({data = {n = 3}})                 -- a table goes as JSON
                send({comment = "keep this open"})
                send({retry = 1500, data = "last"})
            end)
        end)
        local base = start(app)
        local res = assert(client.fetch(base .. "/events", {stream = true}))
        test.eq({res.headers["content-type"], res.headers["cache-control"]}, {"text/event-stream", "no-cache"})
        local got = {}
        while true do
            local event = res:event()
            if not event then break end
            got[#got + 1] = event
        end
        test.eq(got, {
            {event = "message", data = "plain"},
            {event = "tick", id = "1", data = "line one\nline two"},
            {event = "message", data = '{"n":3}', id = "1"},
            {event = "message", data = "last", id = "1", retry = 1500},
        })
    end)

    test("the client's Last-Event-ID; a closed client ends the loop", function()
        local stopped = async.event()
        local app = server.app()
        app:get("/events", function(c)
            local from = tonumber(c:header("Last-Event-ID") or "0")
            return c:sse(function(send)
                local i = from
                while true do
                    i = i + 1
                    if not send({id = tostring(i), data = "n" .. i}) then break end
                    async.sleep(0.01)
                end
                stopped:set()
            end)
        end)
        local base = start(app)
        local res = assert(client.fetch(base .. "/events", {stream = true, headers = {["Last-Event-ID"] = "41"}}))
        test.eq(res:event().data, "n42")
        test.eq(res:event().id, "43")
        res:close()
        async.timeout(5, function() stopped:wait() end)
        assert(stopped:is_set(), "the server noticed the client left")
    end)

    test("pings keep idle connections alive; compression flushes each event", function()
        local app = server.app()
        app:use(mw.compress())
        app:get("/quiet", function(c)
            return c:sse(function(send)
                async.sleep(0.25)
                send("after the wait")
            end, {ping = 0.05})
        end)
        local base, port = start(app)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        conn:write("GET /quiet HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
        local all = conn:read_all({timeout = 5})
        conn:close()
        assert(all:find(":\n\n", 1, true), "a ping comment came")
        assert(all:find("data: after the wait", 1, true), all)
        local res = assert(client.fetch(base .. "/quiet", {stream = true, headers = {["Accept-Encoding"] = "gzip"}}))
        test.eq(res.headers["content-encoding"], "gzip")
        test.eq(res:event().data, "after the wait")
    end)

    test("bad events raise; an event too large for the client is an error", function()
        local app = server.app()
        app:get("/bad", function(c) return c:sse(function(send) send({event = "a\nb", data = "x"}) end) end)
        app:get("/huge", function(c) return c:sse(function(send) send(("x"):rep(200000)) end) end)
        local base = start(app)
        local res = assert(client.fetch(base .. "/bad", {stream = true}))
        test.eq(res:event(), nil)
        res = assert(client.fetch(base .. "/huge", {stream = true}))
        local _, _, code = res:event({max = 1000})
        test.eq(code, "too_long")
    end)
end)
