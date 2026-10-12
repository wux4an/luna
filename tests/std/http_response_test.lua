-- @std.http.server's responses (docs/specs/std-http.md, "Responses"):
-- files with types, ranges, validators and 304s; downloads; streams;
-- views; redirects; cookies; headers; early hints; dropping.
local async = require("@std.async")
local client = require("@std.http.client")
local fs = require("@std.fs")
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
    return ("http://127.0.0.1:%d"):format(port), port
end

local DIR = assert(fs.temp_dir())
test.after_all(function() fs.remove(DIR, {recursive = true}) end)
local TEXT = ("0123456789"):rep(100)
assert(fs.write(DIR .. "/report.txt", TEXT))
assert(fs.write(DIR .. "/logo.png", "\137PNG fake"))
assert(fs.mkdir(DIR .. "/views"))
assert(fs.write(DIR .. "/views/page.lt", "<% layout(\"base.lt\", {title = title}) %><p><%= who %></p>"))
assert(fs.write(DIR .. "/views/base.lt", "<title><%= title %></title><%- content %>"))
assert(fs.write(DIR .. "/views/plain.lt", "hi <%= who %> <%= shout(who) %>"))

local function files_app()
    local app = server.app({views = DIR .. "/views", helpers = {shout = string.upper}})
    app:get("/report", function(c) return c:send_file(DIR .. "/report.txt") end)
    app:get("/logo", function(c) return c:send_file(DIR .. "/logo.png") end)
    app:get("/missing", function(c) return c:send_file(DIR .. "/nope.txt") end)
    app:get("/download", function(c) return c:download(DIR .. "/report.txt", "informe 2026 ñ.txt") end)
    app:get("/page", function(c) return c:render("page.lt", {title = "T", who = "<Ana>"}) end)
    app:get("/plain", function(c) return c:render("plain.lt", {who = "bo"}) end)
    return app
end

test.describe("files", function()
    test("type by extension, length, ETag and Last-Modified; 404 for a missing one", function()
        local base = start(files_app())
        local res = assert(client.fetch(base .. "/report"))
        test.eq({res.status, res:body(), res.headers["content-type"], res.headers["accept-ranges"]},
                {200, TEXT, "text/plain; charset=utf-8", "bytes"})
        assert(res.headers.etag:find('^W/"'), res.headers.etag)
        assert(res.headers["last-modified"]:find("GMT$"))
        test.eq(assert(client.fetch(base .. "/logo")).headers["content-type"], "image/png")
        test.eq(assert(client.fetch(base .. "/missing")).status, 404)
    end)

    test("conditional requests: If-None-Match and If-Modified-Since give 304", function()
        local base = start(files_app())
        local first = assert(client.fetch(base .. "/report"))
        local res = assert(client.fetch(base .. "/report", {headers = {["If-None-Match"] = first.headers.etag}}))
        test.eq({res.status, res:body()}, {304, ""})
        res = assert(client.fetch(base .. "/report", {headers = {["If-Modified-Since"] = first.headers["last-modified"]}}))
        test.eq(res.status, 304)
        res = assert(client.fetch(base .. "/report", {headers = {["If-None-Match"] = '"other"'}}))
        test.eq(res.status, 200)
    end)

    test("ranges: one, several (multipart/byteranges), unsatisfiable, If-Range", function()
        local base = start(files_app())
        local res = assert(client.fetch(base .. "/report", {headers = {Range = "bytes=10-19"}}))
        test.eq({res.status, res:body(), res.headers["content-range"]}, {206, "0123456789", "bytes 10-19/1000"})
        res = assert(client.fetch(base .. "/report", {headers = {Range = "bytes=-5"}}))
        test.eq({res.status, res:body()}, {206, "56789"})
        res = assert(client.fetch(base .. "/report", {headers = {Range = "bytes=0-1,5-6"}}))
        test.eq(res.status, 206)
        assert(res.headers["content-type"]:find("^multipart/byteranges; boundary="))
        assert(res:body():find("Content-Range: bytes 5-6/1000\r\n\r\n56", 1, true))
        res = assert(client.fetch(base .. "/report", {headers = {Range = "bytes=5000-"}}))
        test.eq({res.status, res.headers["content-range"]}, {416, "bytes */1000"})
        res = assert(client.fetch(base .. "/report", {headers = {Range = "bytes=0-1", ["If-Range"] = '"stale"'}}))
        test.eq({res.status, #res:body()}, {200, 1000})
        -- too many ranges: the whole file instead
        local many = {}
        for i = 0, 40 do many[#many + 1] = ("%d-%d"):format(i, i) end
        res = assert(client.fetch(base .. "/report", {headers = {Range = "bytes=" .. table.concat(many, ",")}}))
        test.eq(res.status, 200)
    end)

    test("downloads: Content-Disposition with an ASCII name and the UTF-8 one", function()
        local base = start(files_app())
        local res = assert(client.fetch(base .. "/download"))
        test.eq(res.headers["content-disposition"],
                [[attachment; filename="informe 2026 _.txt"; filename*=UTF-8''informe%202026%20%C3%B1.txt]])
    end)

    test("a HEAD of a file sends its length, no body", function()
        local base = start(files_app())
        local res = assert(client.fetch(base .. "/report", {method = "HEAD"}))
        test.eq({res.status, res.headers["content-length"], res:body()}, {200, "1000", ""})
    end)
end)

test.describe("views", function()
    test("render with layouts and helpers, escaped", function()
        local base = start(files_app())
        local res = assert(client.fetch(base .. "/page"))
        test.eq({res:body(), res.headers["content-type"]}, {"<title>T</title><p>&lt;Ana&gt;</p>", "text/html; charset=utf-8"})
        test.eq(assert(client.fetch(base .. "/plain")):body(), "hi bo BO")
    end)

    test("from an @std.embed-like file system, with a default layout", function()
        local views = {read = function(_, name)
            local all = {["home.lt"] = "<b><%= x %></b>", ["frame.lt"] = "[<%- content %>]"}
            return all[name]
        end}
        local app = server.app({views = views, layout = "frame.lt"})
        app:get("/", function(c) return c:render("home.lt", {x = 1}) end)
        test.eq(assert(client.fetch(start(app) .. "/")):body(), "[<b>1</b>]")
    end)
end)

test.describe("other responses", function()
    test("stream: chunked, in pieces as they are written", function()
        local app = server.app()
        app:get("/s", function(c)
            return c:type("text"):stream(function(write)
                for i = 1, 3 do write(("part %d\n"):format(i)) end
            end)
        end)
        local res = assert(client.fetch(start(app) .. "/s"))
        test.eq({res:body(), res.headers["transfer-encoding"], res.headers["content-type"]},
                {"part 1\npart 2\npart 3\n", "chunked", "text/plain; charset=utf-8"})
    end)

    test("redirects: 303 by default, a status, a named route, back only to the same origin", function()
        local app = server.app()
        app:get("/user/:id", function(c) return c:text(c:param("id")) end):name("user")
        app:post("/login", function(c) return c:redirect("/home") end)
        app:get("/moved", function(c) return c:redirect("/new", 301) end)
        app:get("/to-user", function(c) return c:redirect():route("user", {id = 7}) end)
        app:get("/back", function(c) return c:redirect():back("/fallback") end)
        local base = start(app)
        local res = assert(client.fetch(base .. "/login", {method = "POST", redirects = 0}))
        test.eq({res.status, res.headers.location}, {303, "/home"})
        test.eq(assert(client.fetch(base .. "/moved", {redirects = 0})).status, 301)
        test.eq(assert(client.fetch(base .. "/to-user", {redirects = 0})).headers.location, "/user/7")
        res = assert(client.fetch(base .. "/back", {redirects = 0, headers = {Referer = base .. "/user/1?x=1"}}))
        test.eq(res.headers.location, "/user/1?x=1")
        res = assert(client.fetch(base .. "/back", {redirects = 0, headers = {Referer = "https://evil.example/x"}}))
        test.eq(res.headers.location, "/fallback")
    end)

    test("cookies, Vary, Link, attachment, type", function()
        local app = server.app()
        app:get("/", function(c)
            c:set_cookie("session", "abc", {http_only = true, secure = true, same_site = "lax", max_age = 3600})
            c:clear_cookie("old")
            c:vary("Accept-Language")
            c:links({next = "/p/3", last = "/p/9"})
            c:attachment("data.csv")
            return c:type("csv"):send("a,b\n")
        end)
        local res = assert(client.fetch(start(app) .. "/"))
        test.eq(res.headers:all("set-cookie"), {"session=abc; Path=/; Max-Age=3600; Secure; HttpOnly; SameSite=Lax",
                                                "old=; Path=/; Expires=Thu, 01 Jan 1970 00:00:00 GMT; Max-Age=0"})
        test.eq({res.headers.vary, res.headers.link, res.headers["content-disposition"], res.headers["content-type"]},
                {"Accept-Language", '</p/9>; rel="last", </p/3>; rel="next"', 'attachment; filename="data.csv"',
                 "text/csv; charset=utf-8"})
    end)

    test("fresh: the client's copy is current", function()
        local app = server.app()
        app:get("/", function(c)
            c:set_header("ETag", '"v1"')
            if c:fresh() then return c:status(304):empty() end
            return c:text("content")
        end)
        local base = start(app)
        test.eq(assert(client.fetch(base .. "/", {headers = {["If-None-Match"] = '"v1"'}})).status, 304)
        test.eq(assert(client.fetch(base .. "/")).status, 200)
    end)

    test("early hints before the answer; drop closes without one", function()
        local app = server.app()
        app:get("/hints", function(c)
            c:early_hints({"</app.css>; rel=preload; as=style"})
            return c:text("page")
        end)
        app:get("/drop", function(c) return c:drop() end)
        local base, port = start(app)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        conn:write("GET /hints HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
        local all = conn:read_all({timeout = 5})
        conn:close()
        assert(all:find("^HTTP/1.1 103 Early Hints\r\nLink: </app.css>; rel=preload; as=style\r\n\r\nHTTP/1.1 200 OK"), all)
        local _, _, code = client.fetch(base .. "/drop")
        test.eq(code, "closed")
    end)
end)
