-- @std.http.server's context, the request side (docs/specs/std-http.md,
-- "The context"): the URL, the client's address under trust rules,
-- parameters, query, headers, cookies, negotiation, bodies, binding,
-- forms and uploads.
local async = require("@std.async")
local client = require("@std.http.client")
local http = require("@std.http")
local net = require("@std.net")
local schema = require("@std.schema")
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

-- An app with one route answering `fn(c)` as JSON.
local function probe(method, path, fn, opts)
    local app = server.app(opts and opts.app)
    app:add({method}, path, function(c) return c:json(fn(c)) end)
    return start(app, opts and opts.listen)
end

test.describe("the request", function()
    test("method, path, URLs, protocol, scheme, host and port", function()
        local base, port = probe("GET", "/a/:b", function(c)
            return {c:method(), c:path(), c:original_url(), c:full_url(), c:base_url(), c:protocol(), c:scheme(),
                    c:secure(), c:host(), c:hostname(), c:port(), c:route().path}
        end)
        local got = assert(assert(client.fetch(base .. "/a/x%20y?q=1")):json())
        test.eq(got, {"GET", "/a/x%20y", "/a/x%20y?q=1", base .. "/a/x%20y?q=1", base, "HTTP/1.1", "http", false,
                      "127.0.0.1:" .. port, "127.0.0.1", port, "/a/:b"})
    end)

    test("user agent, referer, xhr, local, subdomains", function()
        local base = probe("GET", "/", function(c)
            return {c:user_agent(), c:referer(), c:xhr(), c:is_from_local(), c:subdomains(), c:subdomains(1)}
        end)
        local got = assert(assert(client.fetch(base .. "/", {headers = {Host = "tobi.ferrets.example.com",
            ["User-Agent"] = "probe", Referer = "https://x/", ["X-Requested-With"] = "XMLHttpRequest"}})):json())
        test.eq(got, {"probe", "https://x/", true, true, {"tobi", "ferrets"}, {"tobi", "ferrets", "example"}})
    end)
end)

test.describe("the client's address", function()
    test("the peer's address unless a trusted proxy says otherwise", function()
        local base = probe("GET", "/", function(c) return {c:ip(), c:ips(), c:scheme()} end)
        local spoof = {headers = {["X-Forwarded-For"] = "6.6.6.6", ["X-Forwarded-Proto"] = "https"}}
        test.eq(assert(assert(client.fetch(base .. "/", spoof)):json()), {"127.0.0.1", {}, "http"})
        base = probe("GET", "/", function(c) return {c:ip(), c:ips(), c:scheme()} end,
                     {listen = {proxy = {trusted = {"127.0.0.0/8", "10.0.0.0/8"}, header = "X-Forwarded-For"}}})
        local chain = {headers = {["X-Forwarded-For"] = "6.6.6.6, 203.0.113.9, 10.1.2.3", ["X-Forwarded-Proto"] = "https"}}
        test.eq(assert(assert(client.fetch(base .. "/", chain)):json()),
                {"203.0.113.9", {"6.6.6.6", "203.0.113.9", "10.1.2.3"}, "https"})
        local junk = {headers = {["X-Forwarded-For"] = "not an address"}}
        test.eq(assert(assert(client.fetch(base .. "/", junk)):json())[1], "127.0.0.1")
    end)

    test("X-Real-IP from a trusted proxy", function()
        local base = probe("GET", "/", function(c) return {c:ip()} end,
                           {listen = {proxy = {trusted = {"127.0.0.1"}, header = "X-Real-IP"}}})
        test.eq(assert(assert(client.fetch(base .. "/", {headers = {["X-Real-IP"] = "198.51.100.7"}})):json()),
                {"198.51.100.7"})
    end)
end)

test.describe("parameters, query, headers, cookies", function()
    test("typed parameters; malformed is 400, absent the default", function()
        local base = probe("GET", "/n/:id/:f?", function(c)
            return {c:param("id"), c:param_int("id"), c:param("f", "none"), c:param_float("f", 1.5)}
        end)
        test.eq(assert(assert(client.fetch(base .. "/n/42")):json()), {"42", 42, "none", 1.5})
        local res = assert(client.fetch(base .. "/n/x"))
        test.eq(res.status, 400)
        assert(res:body():find("param 'id'", 1, true), res:body())
    end)

    test("query values, typed, repeated; headers and cookies", function()
        local base = probe("GET", "/", function(c)
            return {c:query("q", ""), c:query_int("page", 1), c:query_bool("all", false), c:queries().tag,
                    c:header("X-Token"), c:headers()["x-token"], c:cookie("session"), c:cookies()}
        end)
        local got = assert(assert(client.fetch(base .. "/?q=lua+http&page=3&all=true&tag=a&tag=b",
            {headers = {["X-Token"] = "t", Cookie = "session=abc; theme=dark"}})):json())
        test.eq(got, {"lua http", 3, true, {"a", "b"}, "t", "t", "abc", {session = "abc", theme = "dark"}})
        test.eq(assert(client.fetch(base .. "/?page=two")).status, 400)
        test.eq(assert(client.fetch(base .. "/?all=maybe")).status, 400)
    end)
end)

test.describe("negotiation", function()
    test("accepts, is, media type and charset", function()
        local base = probe("POST", "/", function(c)
            return {c:accepts("json", "html"), c:accepts_encodings("br", "gzip"), c:accepts_languages("es", "en"),
                    c:is("json"), c:is("form"), c:media_type(), c:charset()}
        end)
        local got = assert(assert(client.fetch(base .. "/", {method = "POST", body = "{}", headers = {
            Accept = "text/html;q=0.5, application/json", ["Accept-Encoding"] = "gzip", ["Accept-Language"] = "es-PA, es",
            ["Content-Type"] = "application/json; charset=UTF-8"}})):json())
        test.eq(got, {"json", "gzip", "es", true, false, "application/json", "utf-8"})
    end)

    test("format: one answer per type; 406 when none fits", function()
        local app = server.app()
        app:get("/", function(c)
            return c:format({
                json = function() return c:json({name = "Ana"}) end,
                html = function() return c:html("<b>Ana</b>") end,
            })
        end)
        local base = start(app)
        test.eq(assert(client.fetch(base .. "/", {headers = {Accept = "application/json"}})):body(), '{"name":"Ana"}')
        test.eq(assert(client.fetch(base .. "/", {headers = {Accept = "text/html"}})):body(), "<b>Ana</b>")
        test.eq(assert(client.fetch(base .. "/", {headers = {Accept = "*/*"}})):body(), "<b>Ana</b>")
        test.eq(assert(client.fetch(base .. "/", {headers = {Accept = "image/png"}})).status, 406)
    end)
end)

test.describe("bodies", function()
    test("body, json_body; a malformed JSON body is 400", function()
        local base = probe("POST", "/", function(c) return {c:body(), c:json_body()} end)
        test.eq(assert(assert(client.fetch(base .. "/", {method = "POST", json = {a = 1}})):json()),
                {'{"a":1}', {a = 1}})
        test.eq(assert(client.fetch(base .. "/", {method = "POST", body = "{nope"})).status, 400)
    end)

    test("the body limit: 413 by Content-Length and by what arrives", function()
        local base, port = probe("POST", "/", function(c) return {#c:body()} end, {app = {body_limit = 100}})
        test.eq(assert(client.fetch(base .. "/", {method = "POST", body = ("x"):rep(100)})):json(), {100})
        test.eq(assert(client.fetch(base .. "/", {method = "POST", body = ("x"):rep(101)})).status, 413)
        local parts, i = {("x"):rep(60), ("x"):rep(60)}, 0
        test.eq(assert(client.fetch(base .. "/", {method = "POST", body = function() i = i + 1 return parts[i] end})).status,
                413)
        -- Expect: 100-continue with a body too large: refused before it is sent
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        conn:write("POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 1000\r\nExpect: 100-continue\r\n\r\n")
        test.eq(conn:read_line({timeout = 5}), "HTTP/1.1 413 Content Too Large")
        conn:close()
    end)

    test("Expect: 100-continue is answered when the handler reads the body", function()
        local _, port = probe("POST", "/", function(c) return {c:body()} end)
        local conn = assert(net.tcp.connect("127.0.0.1", port))
        conn:write("POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\nExpect: 100-continue\r\n\r\n")
        test.eq(conn:read_line({timeout = 5}), "HTTP/1.1 100 Continue")
        test.eq(conn:read_line({timeout = 5}), "")
        conn:write("hello")
        test.eq(conn:read_line({timeout = 5}), "HTTP/1.1 200 OK")
        conn:close()
    end)

    test("bind: from the body by type, from the query, from all; 422 with every error", function()
        local NewUser = schema.table({name = schema.string({min = 1}), age = schema.optional(schema.integer())})
        local app = server.app()
        app:post("/users", function(c) return c:json(c:bind(NewUser)) end)
        app:get("/search", function(c)
            return c:json(c:bind(schema.table({q = schema.string(), page = schema.string({default = "1"})}),
                                 {from = "query"}))
        end)
        app:post("/all/:name", function(c) return c:json(c:bind(NewUser, {from = "all"})) end)
        local base = start(app)
        test.eq(assert(client.fetch(base .. "/users", {method = "POST", json = {name = "Ana", age = 30, extra = 1}})):json(),
                {name = "Ana", age = 30})
        test.eq(assert(client.fetch(base .. "/users", {method = "POST", form = {name = "Bo"}})):json(), {name = "Bo"})
        local res = assert(client.fetch(base .. "/users", {method = "POST", json = {name = ""},
                                                           headers = {Accept = "application/json"}}))
        test.eq(res.status, 422)
        local details = assert(res:json()).details
        test.eq(details[1].path, "name")
        test.eq(assert(client.fetch(base .. "/search?q=lua")):json(), {q = "lua", page = "1"})
        test.eq(assert(client.fetch(base .. "/all/Cy", {method = "POST", json = {age = 3}})):json(), {name = "Cy", age = 3})
    end)

    test("forms and uploads; files are removed after the request", function()
        local fs = require("@std.fs")
        local saved
        local app = server.app()
        app:post("/up", function(c)
            local f = c:form_file("avatar")
            saved = f.path
            return c:json({fields = c:form(), name = f.filename, size = f.size, body = f:read(),
                           count = #c:form_files("avatar")})
        end)
        local base = start(app)
        local big = ("z"):rep(2 * 1024 * 1024)
        local got = assert(assert(client.fetch(base .. "/up", {method = "POST", multipart = {
            title = "hi", avatar = {filename = "me.png", content = big}}})):json())
        test.eq({got.fields, got.name, got.size, #got.body, got.count}, {{title = "hi"}, "me.png", #big, #big, 1})
        assert(saved, "a 2 MiB file went to disk")
        test.eq(fs.exists(saved), false)
        local res = assert(client.fetch(base .. "/up", {method = "POST", body = "plain",
                                                        headers = {["Content-Type"] = "text/plain"}}))
        test.eq(res.status, 400)
    end)
end)

test.describe("errors in handlers", function()
    test("http errors raised from deep inside are answered", function()
        local base = probe("GET", "/", function() error(http.error.conflict("taken")) end)
        local res = assert(client.fetch(base .. "/"))
        test.eq({res.status, res:body()}, {409, "taken"})
    end)
end)

test.describe("found by the server's review", function()
    test("an X-Forwarded-For entry that does not parse is not skipped; ip:port is read; Proto is the rightmost", function()
        local base = probe("GET", "/", function(c) return {c:ip(), c:scheme()} end,
                           {listen = {proxy = {trusted = {"127.0.0.1"}}}})
        local function get(xff, proto)
            return assert(assert(client.fetch(base .. "/", {headers = {["X-Forwarded-For"] = xff,
                                                                        ["X-Forwarded-Proto"] = proto}})):json())
        end
        test.eq(get("6.6.6.6, 5.5.5.5:4711", "https, http"), {"5.5.5.5", "http"})
        test.eq(get("6.6.6.6, unknown", "http"), {"127.0.0.1", "http"})
        test.eq(get("[2001:db8::1]:443", "https"), {"2001:db8::1", "https"})
    end)
end)
