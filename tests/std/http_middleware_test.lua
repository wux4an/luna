-- @std.http.middleware (docs/specs/std-http.md, "Middleware"), through
-- app:test: each middleware's behavior and its safe defaults.
local async = require("@std.async")
local http = require("@std.http")
local mw = require("@std.http.middleware")
local server = require("@std.http.server")
local test = require("@std.test")

local function app_with(...)
    local app = server.app()
    for _, m in ipairs({...}) do app:use(m) end
    app:get("/", function(c) return c:text("ok") end)
    app:get("/slow", function(c) async.sleep(0.5) return c:text("late") end)
    app:get("/bug", function() error("boom") end)
    app:post("/upload", function(c) return c:text(tostring(#c:body())) end)
    return app
end

test.describe("basics", function()
    test("logger: common, combined and JSON lines", function()
        local lines = {}
        local app = app_with(mw.logger({output = function(line) lines[#lines + 1] = line end}))
        app:test({path = "/", headers = {["User-Agent"] = "probe"}})
        assert(lines[1]:match('^127%.0%.0%.1 %- %- %[%d%d/%a%a%a/%d%d%d%d:%d%d:%d%d:%d%d %+0000%] "GET / HTTP/1%.1" 200 2$'),
               lines[1])
        app = app_with(mw.logger({format = "combined", output = function(line) lines[#lines + 1] = line end}))
        app:test({path = "/", headers = {["User-Agent"] = "probe", Referer = "https://r/"}})
        assert(lines[2]:find('200 2 "https://r/" "probe"$'), lines[2])
        app = app_with(mw.logger({format = "json", output = function(line) lines[#lines + 1] = line end}))
        app:test({path = "/?token=secret"})
        local entry = require("@std.json").decode(lines[3])
        test.eq({entry.method, entry.path, entry.status, entry.query}, {"GET", "/", 200, nil})
        assert(type(entry.ms) == "number")
        local records = {}
        app = app_with(mw.logger({log = {info = function(msg, fields) records[#records + 1] = {msg, fields} end}}))
        app:test({path = "/"})
        test.eq({records[1][1], records[1][2].status}, {"request", 200})
        test.raises(function() mw.logger({format = "xml"}) end, "format")
    end)

    test("recover: bugs reach a handler, the client sees a bare 500", function()
        local seen
        local app = app_with(mw.recover({handler = function(c, err) seen = tostring(err) end}))
        local res = app:test({path = "/bug"})
        test.eq(res.status, 500)
        assert(seen and seen:find("boom"), seen)
        test.eq(res:body():find("boom"), nil)
    end)

    test("request_id: one per request, or the client's when it is sane", function()
        local app = app_with(mw.request_id())
        local id = app:test({path = "/"}).headers["x-request-id"]
        assert(id and id:match("^%x+$") and #id == 32, id)
        test.eq(app:test({path = "/", headers = {["X-Request-ID"] = "abc-123"}}).headers["x-request-id"], "abc-123")
        local bad = app:test({path = "/", headers = {["X-Request-ID"] = ("x"):rep(500)}}).headers["x-request-id"]
        test.eq(#bad, 32)
    end)

    test("response_time and timeout", function()
        local res = app_with(mw.response_time()):test({path = "/"})
        assert(res.headers["x-response-time"]:match("^%d+%.%dms$"), res.headers["x-response-time"])
        res = app_with(mw.timeout(0.1)):test({path = "/slow"})
        test.eq(res.status, 503)
        test.eq(app_with(mw.timeout(2)):test({path = "/"}).status, 200)
    end)

    test("body_limit: per route, smaller than the app's", function()
        local app = server.app()
        app:post("/small", mw.body_limit("10B"), function(c) return c:text(c:body()) end)
        app:post("/big", function(c) return c:text(tostring(#c:body())) end)
        test.eq(app:test({method = "POST", path = "/small", body = ("x"):rep(11)}).status, 413)
        test.eq(app:test({method = "POST", path = "/small", body = "short"}):body(), "short")
        test.eq(app:test({method = "POST", path = "/big", body = ("x"):rep(11)}):body(), "11")
    end)

    test("skip: a middleware left out when a predicate holds", function()
        local count = 0
        local counter = function(c, next) count = count + 1 return next() end
        local app = server.app()
        app:use(mw.skip(counter, function(c) return c:path() == "/health" end))
        app:get("/health", function(c) return c:text("up") end)
        app:get("/", function(c) return c:text("ok") end)
        app:test({path = "/health"})
        app:test({path = "/"})
        test.eq(count, 1)
    end)
end)

test.describe("errors pass through middlewares as responses", function()
    test("next() always gives a response, even for an error", function()
        local status
        local app = server.app()
        app:use(function(c, next)
            local res = next()
            status = res.status
            return res
        end)
        app:get("/", function() return http.error.teapot and nil or http.error.forbidden() end)
        app:test({path = "/"})
        test.eq(status, 403)
    end)
end)
