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

local crypto = require("@std.crypto")
local encoding = require("@std.encoding")
local json = require("@std.json")

local function ok_app(...)
    local app = server.app()
    for _, m in ipairs({...}) do app:use(m) end
    app:get("/", function(c) return c:text("ok") end)
    app:post("/", function(c) return c:text("posted") end)
    app:get("/me", function(c) return c:json(c.locals.user or c.locals.jwt or {}) end)
    return app
end

test.describe("security", function()
    test("helmet: safe headers by default, each one adjustable; HSTS only over HTTPS", function()
        local res = ok_app(mw.helmet()):test({path = "/"})
        local h = res.headers
        test.eq({h["x-content-type-options"], h["x-frame-options"], h["referrer-policy"],
                 h["cross-origin-opener-policy"], h["strict-transport-security"]},
                {"nosniff", "SAMEORIGIN", "no-referrer", "same-origin", nil})
        assert(h["content-security-policy"]:find("default-src 'self'", 1, true))
        res = ok_app(mw.helmet({csp = "default-src 'none'", frame = "DENY", headers = {["X-Download-Options"] = false}}))
            :test({path = "/", headers = {["X-Forwarded-Proto"] = "https"}})
        test.eq({res.headers["content-security-policy"], res.headers["x-frame-options"], res.headers["x-download-options"]},
                {"default-src 'none'", "DENY", nil})
    end)

    test("cors: no origin until told; listed origins, preflight, credentials", function()
        local res = ok_app(mw.cors()):test({path = "/", headers = {Origin = "https://a.example"}})
        test.eq(res.headers["access-control-allow-origin"], nil)
        local app = ok_app(mw.cors({origins = {"https://a.example"}, credentials = true, max_age = 600,
                                    expose = {"X-Total"}}))
        res = app:test({path = "/", headers = {Origin = "https://a.example"}})
        test.eq({res.headers["access-control-allow-origin"], res.headers["access-control-allow-credentials"],
                 res.headers.vary, res.headers["access-control-expose-headers"]},
                {"https://a.example", "true", "Origin", "X-Total"})
        test.eq(app:test({path = "/", headers = {Origin = "https://evil.example"}}).headers["access-control-allow-origin"], nil)
        res = app:test({method = "OPTIONS", path = "/", headers = {Origin = "https://a.example",
            ["Access-Control-Request-Method"] = "PUT", ["Access-Control-Request-Headers"] = "X-Token"}})
        test.eq({res.status, res.headers["access-control-allow-methods"], res.headers["access-control-allow-headers"],
                 res.headers["access-control-max-age"]}, {204, "GET, HEAD, PUT, PATCH, POST, DELETE", "X-Token", "600"})
        res = ok_app(mw.cors({origins = function(o) return o:find("%.trusted%.example$") ~= nil end}))
            :test({path = "/", headers = {Origin = "https://x.trusted.example"}})
        test.eq(res.headers["access-control-allow-origin"], "https://x.trusted.example")
        test.eq(ok_app(mw.cors({origins = "*"})):test({path = "/", headers = {Origin = "https://z"}}).headers["access-control-allow-origin"], "*")
        test.raises(function() mw.cors({origins = "*", credentials = true}) end, "credentials")
    end)

    test("csrf: Fetch Metadata and Origin decide; safe methods and non-browsers pass", function()
        local app = ok_app(mw.csrf({origins = {"https://partner.example"}}))
        test.eq(app:test({method = "POST", path = "/", headers = {["Sec-Fetch-Site"] = "same-origin"}}).status, 200)
        test.eq(app:test({method = "POST", path = "/", headers = {["Sec-Fetch-Site"] = "cross-site",
                                                                   Origin = "https://evil.example"}}).status, 403)
        test.eq(app:test({method = "POST", path = "/", headers = {["Sec-Fetch-Site"] = "cross-site",
                                                                   Origin = "https://partner.example"}}).status, 200)
        test.eq(app:test({method = "POST", path = "/", headers = {Origin = "http://localhost"}}).status, 200)
        test.eq(app:test({method = "POST", path = "/", headers = {Origin = "https://evil.example"}}).status, 403)
        test.eq(app:test({method = "GET", path = "/", headers = {["Sec-Fetch-Site"] = "cross-site"}}).status, 200)
        test.eq(app:test({method = "POST", path = "/"}).status, 200)
    end)

    test("csrf with tokens: the cookie and the header or field must agree", function()
        local app = server.app()
        app:use(mw.csrf({token = true}))
        app:get("/form", function(c) return c:text(c.locals.csrf_token) end)
        app:post("/", function(c) return c:text("posted") end)
        local jar = require("@std.http.jar").new()
        local token = app:test({path = "/form"}, {cookies = jar}):body()
        test.eq(app:test({method = "POST", path = "/"}, {cookies = jar}).status, 403)
        test.eq(app:test({method = "POST", path = "/", headers = {["X-CSRF-Token"] = token}}, {cookies = jar}).status, 200)
        test.eq(app:test({method = "POST", path = "/", form = {_csrf = token}}, {cookies = jar}).status, 200)
        test.eq(app:test({method = "POST", path = "/", headers = {["X-CSRF-Token"] = "forged"}}, {cookies = jar}).status, 403)
    end)

    test("host_authorization: only the hosts listed", function()
        local app = ok_app(mw.host_authorization({hosts = {"example.com", ".example.org"}}))
        test.eq(app:test({path = "/", headers = {Host = "example.com"}}).status, 200)
        test.eq(app:test({path = "/", headers = {Host = "api.example.org:8080"}}).status, 200)
        test.eq(app:test({path = "/", headers = {Host = "evil.com"}}).status, 403)
        test.raises(function() mw.host_authorization({hosts = {}}) end, "hosts")
    end)

    test("encrypt_cookie: values encrypted on the way out, decrypted on the way in", function()
        local key = crypto.random(32)
        local app = server.app()
        app:use(mw.encrypt_cookie({key = key, except = {"theme"}}))
        app:get("/set", function(c)
            c:set_cookie("session", "s3cret")
            c:set_cookie("theme", "dark")
            return c:text("set")
        end)
        app:get("/get", function(c) return c:json({c:cookie("session"), c:cookie("theme")}) end)
        local jar = require("@std.http.jar").new()
        local res = app:test({path = "/set"}, {cookies = jar})
        local set = table.concat(res.headers:all("set-cookie"), "\n")
        test.eq(set:find("s3cret", 1, true), nil)
        assert(set:find("theme=dark", 1, true))
        test.eq(app:test({path = "/get"}, {cookies = jar}):json(), {"s3cret", "dark"})
        test.eq(app:test({path = "/get", headers = {Cookie = "session=forged"}}):json()[1], nil)
        test.raises(function() mw.encrypt_cookie({key = "short"}) end, "32")
    end)
end)

test.describe("authentication", function()
    test("basic_auth: 401 with a challenge, then the user", function()
        local app = ok_app(mw.basic_auth({users = {ana = "pw"}, realm = "notes"}))
        local res = app:test({path = "/me"})
        test.eq({res.status, res.headers["www-authenticate"]}, {401, 'Basic realm="notes", charset="UTF-8"'})
        local good = "Basic " .. encoding.base64.encode("ana:pw")
        test.eq(app:test({path = "/me", headers = {Authorization = good}}):json(), "ana")
        test.eq(app:test({path = "/me", headers = {Authorization = "Basic " .. encoding.base64.encode("ana:no")}}).status,
                401)
        test.eq(app:test({path = "/me", headers = {Authorization = "Basic !!!"}}).status, 401)
    end)

    test("key_auth: a header, the bearer scheme, a query parameter", function()
        local keys = {k1 = true}
        local validate = function(key) return keys[key] == true end
        test.eq(ok_app(mw.key_auth({validate = validate})):test({path = "/", headers = {["X-API-Key"] = "k1"}}).status, 200)
        test.eq(ok_app(mw.key_auth({validate = validate})):test({path = "/"}).status, 401)
        test.eq(ok_app(mw.key_auth({keys = {"k1"}, lookup = "bearer"}))
                    :test({path = "/", headers = {Authorization = "Bearer k1"}}).status, 200)
        test.eq(ok_app(mw.key_auth({keys = {"k1"}, lookup = "query:api_key"})):test({path = "/", query = {api_key = "k1"}}).status,
                200)
    end)

    test("jwt: HS256 and ES256 tokens; expiry, wrong algorithm and none refused", function()
        local secret = "a long and random secret, 32+ bytes"
        local token = mw.jwt_sign({sub = "ana", exp = os.time() + 60}, {secret = secret})
        local app = ok_app(mw.jwt({secret = secret}))
        test.eq(app:test({path = "/me", headers = {Authorization = "Bearer " .. token}}):json().sub, "ana")
        test.eq(app:test({path = "/me"}).status, 401)
        local expired = mw.jwt_sign({sub = "ana", exp = os.time() - 10}, {secret = secret})
        test.eq(app:test({path = "/me", headers = {Authorization = "Bearer " .. expired}}).status, 401)
        local function b64(s) return (encoding.base64.encode(s, {url = true, padding = false})) end
        local none = b64(json.encode({alg = "none", typ = "JWT"})) .. "." .. b64(json.encode({sub = "root"})) .. "."
        test.eq(app:test({path = "/me", headers = {Authorization = "Bearer " .. none}}).status, 401)
        local key = crypto.ecdsa.keypair("P-256")
        local es = mw.jwt_sign({sub = "bo"}, {key = key, algorithm = "ES256"})
        local es_app = ok_app(mw.jwt({key = key:public()}))
        test.eq(es_app:test({path = "/me", headers = {Authorization = "Bearer " .. es}}):json().sub, "bo")
        -- an HS256 token signed with the public key's bytes is not accepted by an ES256 verifier
        local confused = mw.jwt_sign({sub = "evil"}, {secret = key:public():pem()})
        test.eq(es_app:test({path = "/me", headers = {Authorization = "Bearer " .. confused}}).status, 401)
        local iss_app = ok_app(mw.jwt({secret = secret, issuer = "notes", audience = "api"}))
        local wrong = mw.jwt_sign({iss = "other", aud = "api"}, {secret = secret})
        test.eq(iss_app:test({path = "/me", headers = {Authorization = "Bearer " .. wrong}}).status, 401)
    end)

    test("session: kept between requests, regenerated, destroyed; the store expires them", function()
        local app = server.app()
        app:use(mw.session())
        app:post("/login", function(c)
            c.locals.session:regenerate()
            c.locals.session:set("user", c:form().user)
            return c:text("in")
        end)
        app:get("/me", function(c) return c:text(c.locals.session:get("user") or "nobody") end)
        app:post("/logout", function(c) c.locals.session:destroy() return c:text("out") end)
        local jar = require("@std.http.jar").new()
        local res = app:test({method = "POST", path = "/login", form = {user = "ana"}}, {cookies = jar})
        local cookie = res.headers["set-cookie"]
        assert(cookie:find("HttpOnly") and cookie:find("SameSite=Lax"), cookie)
        test.eq(app:test({path = "/me"}, {cookies = jar}):body(), "ana")
        test.eq(app:test({path = "/me"}):body(), "nobody")
        app:test({method = "POST", path = "/logout"}, {cookies = jar})
        test.eq(app:test({path = "/me"}, {cookies = jar}):body(), "nobody")
        -- a session id the server never made is ignored
        test.eq(app:test({path = "/me", headers = {Cookie = "session=made-up"}}):body(), "nobody")
    end)

    test("file_store: kept on disk; a session it cannot write is an error, never lost silently", function()
        local fs = require("@std.fs")
        local dir = assert(fs.temp_dir())
        local store = mw.file_store(dir .. "/sessions")
        store.set("id", {user = "ana"}, 60)
        test.eq(store.get("id"), {user = "ana"})
        assert(fs.chmod(dir .. "/sessions", "500"))
        if not fs.write(dir .. "/sessions/probe", "") then  -- root writes anyway: nothing to check
            test.raises(function() store.set("other", {}, 60) end, "middleware.file_store: ")
        end
        assert(fs.chmod(dir .. "/sessions", "700"))
        fs.remove(dir, {recursive = true})
    end)

    test("flash: a message and the form's input for the next request, once", function()
        local app = server.app()
        app:use(mw.flash({secret = crypto.random(32)}))
        app:post("/login", function(c)
            return c:redirect():with("error", "wrong password"):with_input():back("/login")
        end)
        app:get("/login", function(c) return c:json({c:flash("error"), c:old_input("email"), c:old_input("password")}) end)
        local jar = require("@std.http.jar").new()
        app:test({method = "POST", path = "/login", form = {email = "a@x.org", password = "hunter2"}}, {cookies = jar})
        test.eq(app:test({path = "/login"}, {cookies = jar}):json(), {"wrong password", "a@x.org"})
        test.eq(app:test({path = "/login"}, {cookies = jar}):json(), {})
    end)
end)

local fs = require("@std.fs")
local gzip = require("@std.compress.gzip")

test.describe("traffic", function()
    test("limiter: a fixed or sliding window per key; 429 with Retry-After and the RateLimit headers", function()
        local app = ok_app(mw.limiter({max = 2, window = 60}))
        test.eq({app:test({path = "/"}).status, app:test({path = "/"}).status}, {200, 200})
        local res = app:test({path = "/"})
        test.eq(res.status, 429)
        assert(tonumber(res.headers["retry-after"]) > 0)
        test.eq(res.headers["ratelimit-limit"], "2")
        app = ok_app(mw.limiter({max = 1, window = 60, key = function(c) return c:header("X-User") end, sliding = true}))
        test.eq(app:test({path = "/", headers = {["X-User"] = "a"}}).status, 200)
        test.eq(app:test({path = "/", headers = {["X-User"] = "b"}}).status, 200)
        test.eq(app:test({path = "/", headers = {["X-User"] = "a"}}).status, 429)
    end)

    test("idempotency: the same key gets the same answer once, without running twice", function()
        local runs = 0
        local app = server.app()
        app:use(mw.idempotency())
        app:post("/pay", function(c) runs = runs + 1 return c:status(201):text("paid " .. runs) end)
        local key = {["Idempotency-Key"] = "k-1"}
        local first = app:test({method = "POST", path = "/pay", headers = key})
        local again = app:test({method = "POST", path = "/pay", headers = key})
        test.eq({first.status, first:body(), again.status, again:body(), again.headers["idempotent-replayed"], runs},
                {201, "paid 1", 201, "paid 1", "true", 1})
        test.eq(app:test({method = "POST", path = "/pay"}):body(), "paid 2")
        test.eq(app:test({method = "POST", path = "/pay", headers = {["Idempotency-Key"] = ("x"):rep(300)}}).status, 400)
    end)

    test("cache: GET answers kept for a while; no-store and cookies are not cached", function()
        local runs = 0
        local app = server.app()
        app:use(mw.cache({expiration = 60}))
        app:get("/n", function(c) runs = runs + 1 return c:text(tostring(runs)) end)
        app:get("/private", function(c) runs = runs + 1 c:set_header("Cache-Control", "no-store") return c:text("p") end)
        app:get("/cookie", function(c) runs = runs + 1 c:set_cookie("a", "b") return c:text("c") end)
        test.eq({app:test({path = "/n"}):body(), app:test({path = "/n"}):body()}, {"1", "1"})
        test.eq(app:test({path = "/n"}).headers["x-cache"], "hit")
        test.eq(app:test({path = "/n", headers = {["Cache-Control"] = "no-cache"}}):body(), "2")
        app:test({path = "/private"}) app:test({path = "/private"})
        app:test({path = "/cookie"}) app:test({path = "/cookie"})
        test.eq(runs, 6)
    end)

    test("etag: a validator for bodies; a match is a 304", function()
        local app = ok_app(mw.etag())
        local tag = app:test({path = "/"}).headers.etag
        assert(tag and tag:match('^W/"'), tag)
        local res = app:test({path = "/", headers = {["If-None-Match"] = tag}})
        test.eq({res.status, res:body()}, {304, ""})
    end)
end)

test.describe("content", function()
    local big = ("compressible text "):rep(200)

    test("compress: gzip when accepted, above the minimum size, for compressible types; Vary", function()
        local app = server.app()
        app:use(mw.compress())
        app:get("/big", function(c) return c:text(big) end)
        app:get("/small", function(c) return c:text("tiny") end)
        app:get("/png", function(c) return c:type("png"):send(big) end)
        local res = app:test({path = "/big", headers = {["Accept-Encoding"] = "gzip"}})
        test.eq({res.headers["content-encoding"], res.headers.vary}, {"gzip", "Accept-Encoding"})
        test.eq(assert(gzip.decompress(res:body())), big)
        test.eq(app:test({path = "/big"}).headers["content-encoding"], nil)
        test.eq(app:test({path = "/small", headers = {["Accept-Encoding"] = "gzip"}}).headers["content-encoding"], nil)
        test.eq(app:test({path = "/png", headers = {["Accept-Encoding"] = "gzip"}}).headers["content-encoding"], nil)
    end)

    test("decompress: request bodies, within the body limit", function()
        local app = server.app({body_limit = "1KB"})
        app:use(mw.decompress())
        app:post("/", function(c) return c:text(tostring(#c:body())) end)
        local headers = {["Content-Encoding"] = "gzip"}
        test.eq(app:test({method = "POST", path = "/", body = gzip.compress(("a"):rep(500)), headers = headers}):body(), "500")
        test.eq(app:test({method = "POST", path = "/", body = gzip.compress(("a"):rep(5000)), headers = headers}).status, 413)
        test.eq(app:test({method = "POST", path = "/", body = "not gzip", headers = headers}).status, 400)
        test.eq(app:test({method = "POST", path = "/", body = "x", headers = {["Content-Encoding"] = "x-unknown"}}).status, 415)
    end)

    test("static: files from a directory, an index, no way out of the root, dotfiles hidden", function()
        local root = assert(fs.temp_dir())
        assert(fs.mkdir(root .. "/public/docs", {parents = true}))
        assert(fs.write(root .. "/public/index.html", "<h1>home</h1>"))
        assert(fs.write(root .. "/public/docs/index.html", "docs"))
        assert(fs.write(root .. "/public/app.css", "body{}"))
        assert(fs.write(root .. "/public/app.css.gz", gzip.compress("body{}")))
        assert(fs.write(root .. "/public/.env", "SECRET=1"))
        assert(fs.write(root .. "/secret.txt", "outside"))
        local app = server.app()
        app:use("/assets", mw.static(root .. "/public", {max_age = 3600}))
        app:get("/assets/api", function(c) return c:text("route") end)
        test.eq(app:test({path = "/assets/"}):body(), "<h1>home</h1>")
        local res = app:test({path = "/assets/app.css"})
        test.eq({res:body(), res.headers["content-type"], res.headers["cache-control"]},
                {"body{}", "text/css; charset=utf-8", "public, max-age=3600"})
        res = app:test({path = "/assets/app.css", headers = {["Accept-Encoding"] = "gzip"}})
        test.eq({res.headers["content-encoding"], assert(gzip.decompress(res:body()))}, {"gzip", "body{}"})
        test.eq(app:test({path = "/assets/docs"}):body(), "docs")
        test.eq(app:test({path = "/assets/api"}):body(), "route")
        test.eq(app:test({path = "/assets/../secret.txt"}).status, 404)
        test.eq(app:test({path = "/assets/%2e%2e/secret.txt"}).status, 404)
        test.eq(app:test({path = "/assets/.env"}).status, 404)
        test.eq(app:test({path = "/assets/missing.txt"}).status, 404)
        fs.remove(root, {recursive = true})
    end)

    test("static from an embedded file system, with an SPA fallback", function()
        local files = {["web/index.html"] = "<app>", ["web/main.js"] = "run()"}
        local fake = {
            read = function(_, p) if files[p] then return files[p] end return nil, "missing", "not_found" end,
            exists = function(_, p) return files[p] ~= nil end,
        }
        local app = server.app()
        app:use(mw.static(fake, {root = "web", spa = "index.html"}))
        test.eq(app:test({path = "/main.js"}):body(), "run()")
        test.eq(app:test({path = "/main.js"}).headers["content-type"], "text/javascript; charset=utf-8")
        test.eq(app:test({path = "/users/7"}):body(), "<app>")
        test.eq(app:test({path = "/missing.js"}).status, 404)
    end)

    test("favicon: from a file, cached; 204 without one", function()
        local dir = assert(fs.temp_dir())
        assert(fs.write(dir .. "/f.ico", "ICON"))
        local res = ok_app(mw.favicon(dir .. "/f.ico")):test({path = "/favicon.ico"})
        test.eq({res:body(), res.headers["content-type"]}, {"ICON", "image/vnd.microsoft.icon"})
        test.eq(ok_app(mw.favicon()):test({path = "/favicon.ico"}).status, 204)
        fs.remove(dir, {recursive = true})
    end)
end)

local client = require("@std.http.client")

test.describe("routes", function()
    test("rewrite and redirect with wildcards", function()
        local app = server.app()
        app:pre(mw.rewrite({["/old/*"] = "/new/$1", ["/v1/*/items/*"] = "/items/$2?owner=$1"}))
        app:pre(mw.redirect({["/moved/*"] = "/here/$1"}, 301))
        app:get("/new/*", function(c) return c:text("new " .. c:param("*")) end)
        app:get("/items/:id", function(c) return c:text(c:param("id") .. " of " .. c:query("owner")) end)
        test.eq(app:test({path = "/old/a/b"}):body(), "new a/b")
        test.eq(app:test({path = "/v1/ana/items/7"}):body(), "7 of ana")
        local res = app:test({path = "/moved/x?q=1"})
        test.eq({res.status, res.headers.location}, {301, "/here/x?q=1"})
    end)

    test("trailing_slash: redirect to the path without it, or rewrite in place", function()
        local app = server.app({strict_routing = true})
        app:pre(mw.trailing_slash())
        app:get("/a", function(c) return c:text("a") end)
        local res = app:test({path = "/a/?x=1"})
        test.eq({res.status, res.headers.location}, {301, "/a?x=1"})
        test.eq(app:test({method = "POST", path = "/a/"}).status, 308)
        local quiet = server.app({strict_routing = true})
        quiet:pre(mw.trailing_slash({redirect = false}))
        quiet:get("/a", function(c) return c:text("a") end)
        test.eq(quiet:test({path = "/a/"}):body(), "a")
        test.eq(app:test({path = "//evil.com/"}).headers.location, "/evil.com")
    end)

    test("method_override: a form's POST as PUT, PATCH or DELETE", function()
        local app = server.app()
        app:pre(mw.method_override())
        app:delete("/x", function(c) return c:text("deleted") end)
        test.eq(app:test({method = "POST", path = "/x", form = {_method = "DELETE"}}):body(), "deleted")
        test.eq(app:test({method = "POST", path = "/x", headers = {["X-HTTP-Method-Override"] = "DELETE"}}):body(), "deleted")
        test.eq(app:test({method = "POST", path = "/x", form = {_method = "TRACE"}}).status, 405)
    end)
end)

test.describe("operation", function()
    test("healthcheck: liveness, readiness from checks", function()
        local ready = false
        local app = ok_app(mw.healthcheck({ready = function() return ready end}))
        test.eq(app:test({path = "/livez"}).status, 200)
        test.eq(app:test({path = "/readyz"}).status, 503)
        ready = true
        test.eq(app:test({path = "/readyz"}):body(), "OK")
        test.eq(app:test({path = "/startupz"}).status, 200)
    end)

    test("metrics: Prometheus text, by route, method and status", function()
        local app = server.app()
        app:use(mw.metrics())
        app:get("/users/:id", function(c) return c:text("u") end)
        app:test({path = "/users/1"})
        app:test({path = "/users/2"})
        app:test({path = "/nope"})
        local text = app:test({path = "/metrics"}):body()
        assert(text:find('http_requests_total{method="GET",route="/users/:id",status="200"} 2', 1, true), text)
        assert(text:find('route="unmatched",status="404"} 1', 1, true), text)
        assert(text:find("# TYPE http_request_duration_seconds histogram", 1, true), text)
        assert(text:find('http_request_duration_seconds_bucket{le="+Inf"}', 1, true), text)
    end)

    test("paginate: page and per_page checked into c.locals.page", function()
        local app = server.app()
        app:use(mw.paginate({default = 10, max = 50}))
        app:get("/", function(c) return c:json(c.locals.page) end)
        test.eq(app:test({path = "/"}):json(), {page = 1, per_page = 10, offset = 0, limit = 10})
        test.eq(app:test({path = "/", query = {page = 3, per_page = 20}}):json(), {page = 3, per_page = 20, offset = 40, limit = 20})
        test.eq(app:test({path = "/", query = {per_page = 500}}):json().per_page, 50)
        test.eq(app:test({path = "/", query = {page = 0}}).status, 400)
    end)

    test("body_dump: what came and went, for debugging", function()
        local seen
        local app = server.app()
        app:use(mw.body_dump(function(c, request, response) seen = {request, response} end))
        app:post("/", function(c) return c:text("got " .. c:body()) end)
        app:test({method = "POST", path = "/", body = "hi"})
        test.eq(seen, {"hi", "got hi"})
    end)

    test("proxy: forwards, balances, retries a dead target, strips hop-by-hop headers", function()
        local function upstream(name)
            local app = server.app()
            app:all("/*", function(c)
                return c:json({name = name, path = c:path(), query = c:query("q"), xff = c:header("X-Forwarded-For"),
                               host = c:header("X-Forwarded-Host"), body = c:body(), conn = c:header("X-Hop")})
            end)
            local ready, port = async.event(), nil
            app:on("listen", function(info) port = info.addresses[1].port ready:set() end)
            local task = async.spawn(function() app:listen("127.0.0.1:0") end)
            ready:wait()
            return ("http://127.0.0.1:%d"):format(port), function() app:shutdown(1) task:wait() end
        end
        local a, stop_a = upstream("a")
        local b, stop_b = upstream("b")
        local dead = "http://127.0.0.1:1"
        local front = server.app()
        front:use("/api", mw.proxy({targets = {a, dead, b}, balance = "round_robin", retries = 2}))
        local names = {}
        for _ = 1, 4 do
            local res = front:test({method = "POST", path = "/api/x", query = {q = "1"}, body = "data",
                                    headers = {Connection = "close, X-Hop", ["X-Hop"] = "secret"}})
            test.eq(res.status, 200)
            local got = res:json()
            names[#names + 1] = got.name
            test.eq({got.path, got.query, got.xff, got.host, got.body, got.conn},
                    {"/api/x", "1", "127.0.0.1", "localhost", "data", nil})
        end
        assert(table.concat(names):find("a") and table.concat(names):find("b"), table.concat(names, ","))
        stop_a()
        stop_b()
        test.eq(front:test({path = "/api/x"}).status, 502)
        test.raises(function() mw.proxy({targets = {}}) end, "targets")
        local _ = client
    end)
end)

-- The checkpoint's security review (docs/specs/std-http.md, decision 41).
test.describe("review fixes", function()
    local fs = require("@std.fs")

    local function upstream()
        local app = server.app()
        app:all("/*", function(c)
            return c:json({xff = c:headers():all("x-forwarded-for"), proto = c:headers():all("x-forwarded-proto"),
                           host = c:headers():all("x-forwarded-host"), real = c:header("x-real-ip"),
                           forwarded = c:header("forwarded"), path = c:path()})
        end)
        local ready, port = async.event(), nil
        app:on("listen", function(info) port = info.addresses[1].port ready:set() end)
        local task = async.spawn(function() app:listen("127.0.0.1:0") end)
        ready:wait()
        return ("http://127.0.0.1:%d"):format(port), function() app:shutdown(1) task:wait() end
    end

    test("proxy: what the client says about its origin never reaches the target", function()
        local target, stop = upstream()
        local front = server.app()
        front:use(mw.proxy({targets = {target}}))
        local got = front:test({path = "/x", headers = {["x-forwarded-for"] = "6.6.6.6",
            ["x-forwarded-proto"] = "https", ["x-forwarded-host"] = "evil.com", ["X-Real-IP"] = "6.6.6.6",
            Forwarded = "for=6.6.6.6"}}):json()
        test.eq({got.xff, got.proto, got.host, got.real, got.forwarded},
                {{"127.0.0.1"}, {"http"}, {"localhost"}, nil, nil})
        test.eq(front:test({path = "/api/..%2fadmin"}).status, 400)
        test.eq(front:test({path = "/a%5c..%5cb"}).status, 400)
        stop()
    end)

    test("redirect and trailing_slash never send a browser to another host", function()
        local app = app_with(mw.trailing_slash())
        local res = app:test({path = "/\\evil.com/"})
        test.eq({res.status, res.headers.location}, {301, "/%5Cevil.com"})
        res = app:test({path = "//evil.com/"})
        assert(not res.headers.location or not res.headers.location:match("^//"), res.headers.location)
        app = app_with(mw.redirect({["/go/*"] = "/$1", ["/out/*"] = "https://docs.example/$1"}))
        test.eq(app:test({path = "/go/\\evil.com"}).headers.location, "/%5Cevil.com")
        test.eq(app:test({path = "/out/page"}).headers.location, "https://docs.example/page")
    end)

    test("cache: never shares answers to requests with credentials; keeps Vary and Host apart", function()
        local app = server.app()
        app:use(mw.cache())
        local n = 0
        app:get("/me", function(c) n = n + 1 return c:text("for " .. (c:header("Cookie") or "anyone") .. " " .. n) end)
        app:get("/lang", function(c)
            return c:set_header("Vary", "Accept-Language"):text(c:header("Accept-Language") or "none")
        end)
        app:get("/host", function(c) return c:text(c:host()) end)
        test.eq(app:test({path = "/me", headers = {Cookie = "sid=alice"}}):body(), "for sid=alice 1")
        test.eq(app:test({path = "/me"}):body(), "for anyone 2")
        test.eq(app:test({path = "/lang", headers = {["Accept-Language"] = "es"}}):body(), "es")
        test.eq(app:test({path = "/lang", headers = {["Accept-Language"] = "en"}}):body(), "en")
        test.eq(app:test({path = "/host", headers = {Host = "evil.com"}}):body(), "evil.com")
        test.eq(app:test({path = "/host"}):body(), "localhost")
    end)

    test("idempotency: keys belong to who sent them, to one body, and never replay cookies", function()
        local app = server.app()
        app:use(mw.idempotency())
        local n = 0
        app:post("/pay", function(c)
            n = n + 1
            if c:body() == "fail" then error("boom") end
            return c:set_header("Set-Cookie", "sid=secret"):text("paid " .. n)
        end)
        local function pay(auth, body)
            return app:test({method = "POST", path = "/pay", body = body or "10",
                             headers = {["Idempotency-Key"] = "order-1", Authorization = auth}})
        end
        test.eq(pay("Bearer alice"):body(), "paid 1")
        local again = pay("Bearer alice")
        test.eq({again:body(), again.headers["set-cookie"], again.headers["idempotent-replayed"]},
                {"paid 1", nil, "true"})
        test.eq(pay("Bearer bob"):body(), "paid 2")
        test.eq(pay("Bearer alice", "20").status, 422)
        -- a failed request does not leave its key running
        test.eq(pay("Bearer carol", "fail").status, 500)
        test.eq(pay("Bearer carol", "fail").status, 500)
    end)

    test("static: a symbolic link out of the directory is not served", function()
        local root = assert(fs.temp_dir())
        assert(fs.mkdir(root .. "/public"))
        assert(fs.write(root .. "/secret.txt", "secret"))
        assert(fs.write(root .. "/public/ok.txt", "ok"))
        assert(fs.symlink(root .. "/secret.txt", root .. "/public/leak.txt"))
        local app = app_with(mw.static(root .. "/public"))
        test.eq(app:test({path = "/ok.txt"}):body(), "ok")
        test.eq(app:test({path = "/leak.txt"}).status, 404)
        fs.remove(root, {recursive = true})
    end)

    test("metrics: made-up methods share one series", function()
        local app = app_with(mw.metrics())
        for i = 1, 5 do app:test({method = "M" .. i, path = "/"}) end
        local text = app:test({path = "/metrics"}):body()
        assert(not text:find('method="M1"', 1, true), text)
    end)
end)
