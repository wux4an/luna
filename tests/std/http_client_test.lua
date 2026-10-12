-- @std.http.client (docs/specs/std-http.md): requests, bodies, responses,
-- timeouts and errors, against a small server written by hand
-- (http_data/raw_server.lua) on loopback, over HTTP and HTTPS.
local async = require("@std.async")
local client = require("@std.http.client")
local gzip = require("@std.compress.gzip")
local json = require("@std.json")
local net = require("@std.net")
local raw = require("http_data.raw_server")
local test = require("@std.test")
local tls = require("@std.tls")

local TLS = "tests/std/tls_data/"

-- Servers of the current test, closed after it.
local open = {}
test.after_each(function()
    for _, close in ipairs(open) do close() end
    open = {}
end)

-- A server that answers each request with `fn(request)` (a raw response).
local function serve(fn)
    local base, state = raw.start(fn)
    open[#open + 1] = state.close
    return base, state
end

local function echo(request)
    return raw.response(200, json.encode({method = request.method, target = request.target, body = request.body,
                                          headers = request.headers}), {["Content-Type"] = "application/json"})
end

test.describe("requests", function()
    test("a GET: status, ok, headers, body, text, json", function()
        local base = serve(echo)
        local res = assert(client.fetch(base .. "/a/b?x=1"))
        test.eq({res.status, res.ok, res.headers["content-type"], res.version, res.url, res.redirected},
                {200, true, "application/json", "1.1", base .. "/a/b?x=1", false})
        local got = assert(res:json())
        test.eq({got.method, got.target, got.headers.host}, {"GET", "/a/b?x=1", base:match("//(.*)")})
        test.eq(res:text(), res:body())
        assert(got.headers["user-agent"]:find("^luna"), got.headers["user-agent"])
        assert(got.headers["accept-encoding"]:find("gzip"), got.headers["accept-encoding"])
    end)

    test("a 4xx or 5xx is a response, not an error", function()
        local base = serve(function() return raw.response(404, "missing") end)
        local res = assert(client.fetch(base .. "/x"))
        test.eq({res.status, res.ok, res:body()}, {404, false, "missing"})
    end)

    test("methods, headers, query merged into the URL", function()
        local base = serve(echo)
        local got = assert(assert(client.fetch(base .. "/q?a=1", {method = "DELETE", query = {b = "two words"},
                                                                  headers = {["X-Token"] = "t", Accept = {"a", "b"}}})):json())
        test.eq({got.method, got.target, got.headers["x-token"], got.headers.accept},
                {"DELETE", "/q?a=1&b=two+words", "t", "a, b"})
    end)

    test("bodies: a string, JSON, a form, multipart, a function, a reader", function()
        local base = serve(echo)
        local function post(opts)
            opts.method = "POST"
            return assert(assert(client.fetch(base .. "/", opts)):json())
        end
        local got = post({body = "raw bytes", headers = {["Content-Type"] = "text/plain"}})
        test.eq({got.body, got.headers["content-length"], got.headers["content-type"]}, {"raw bytes", "9", "text/plain"})
        got = post({json = {name = "Ana"}})
        test.eq({json.decode(got.body), got.headers["content-type"]}, {{name = "Ana"}, "application/json"})
        got = post({form = {q = "a b", tag = {"x", "y"}}})
        test.eq({got.body, got.headers["content-type"]}, {"q=a+b&tag=x&tag=y", "application/x-www-form-urlencoded"})
        got = post({multipart = {title = "hi", file = {filename = "a.txt", content = "data"}}})
        assert(got.headers["content-type"]:find("^multipart/form%-data; boundary="), got.headers["content-type"])
        assert(got.body:find('name="file"; filename="a.txt"', 1, true), got.body)
        local parts = {"a", "b", "c"}
        local i = 0
        got = post({body = function() i = i + 1 return parts[i] end})
        test.eq({got.body, got.headers["transfer-encoding"]}, {"abc", "chunked"})
        local reader = {data = {"x", "y"}, read = function(self) return table.remove(self.data, 1) end}
        got = post({body = reader})
        test.eq(got.body, "xy")
    end)

    test("a gzip body is decoded; an unknown encoding is left as it is", function()
        local base = serve(function(request)
            if request.target == "/gz" then
                return raw.response(200, gzip.compress("squeezed"), {["Content-Encoding"] = "gzip"})
            end
            return raw.response(200, "as is", {["Content-Encoding"] = "x-mystery"})
        end)
        test.eq(assert(client.fetch(base .. "/gz")):body(), "squeezed")
        test.eq(assert(client.fetch(base .. "/other")):body(), "as is")
        test.eq(assert(client.fetch(base .. "/gz", {decompress = false})):body(), gzip.compress("squeezed"))
    end)

    test("HEAD has no body; chunked and read-until-close responses", function()
        local base = serve(function(request, conn)
            if request.method == "HEAD" then return "HTTP/1.1 200 OK\r\nContent-Length: 1000\r\n\r\n" end
            if request.target == "/chunked" then
                return "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n2\r\nde\r\n0\r\n\r\n"
            end
            conn:write("HTTP/1.1 200 OK\r\nConnection: close\r\n\r\nuntil the end")
            return nil
        end)
        local res = assert(client.fetch(base .. "/", {method = "HEAD"}))
        test.eq({res.status, res:body(), res.headers["content-length"]}, {200, "", "1000"})
        test.eq(assert(client.fetch(base .. "/chunked")):body(), "abcde")
        test.eq(assert(client.fetch(base .. "/close")):body(), "until the end")
    end)

    test("1xx responses before the final one are skipped", function()
        local base = serve(function()
            return "HTTP/1.1 103 Early Hints\r\nLink: </a.css>\r\n\r\n" .. raw.response(200, "final")
        end)
        test.eq(assert(client.fetch(base .. "/")):body(), "final")
    end)
end)

test.describe("streaming", function()
    test("read, chunks, lines and close", function()
        local base = serve(function() return raw.response(200, "line 1\nline 2\nlast") end)
        local res = assert(client.fetch(base .. "/", {stream = true}))
        local lines = {}
        for line in res:lines() do lines[#lines + 1] = line end
        test.eq(lines, {"line 1", "line 2", "last"})
        res = assert(client.fetch(base .. "/", {stream = true}))
        local chunks = {}
        for chunk in res:chunks() do chunks[#chunks + 1] = chunk end
        test.eq(table.concat(chunks), "line 1\nline 2\nlast")
        res = assert(client.fetch(base .. "/", {stream = true}))
        test.eq(#assert(res:read(4)) <= 4, true)
        res:close()
        test.raises(function() res:read(1) end, "closed")
    end)
end)

test.describe("limits and timeouts", function()
    test("max_response_bytes, also after decompression", function()
        local base = serve(function(request)
            if request.target == "/bomb" then
                return raw.response(200, gzip.compress(("0"):rep(1024 * 1024)), {["Content-Encoding"] = "gzip"})
            end
            return raw.response(200, ("x"):rep(2000))
        end)
        local res, message, code = client.fetch(base .. "/big", {max_response_bytes = 1000})
        test.eq({res, code}, {nil, "too_long"})
        assert(message:find("1000", 1, true), message)
        test.eq(select(3, client.fetch(base .. "/bomb", {max_response_bytes = 4096})), "too_long")
        test.eq(#assert(client.fetch(base .. "/big", {max_response_bytes = 2000})):body(), 2000)
    end)

    test("timeout bounds the whole request; the server never answering is a timeout", function()
        local base = serve(function() async.sleep(5) return raw.response(200, "late") end)
        local started = os.clock()
        local res, _, code = client.fetch(base .. "/", {timeout = 0.3})
        test.eq({res, code}, {nil, "timeout"})
        assert(os.clock() - started < 2)
    end)

    test("refused, no such host, a malformed response", function()
        local server = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = server:address()
        server:close()
        test.eq(select(3, client.fetch(("http://127.0.0.1:%d/"):format(port))), "refused")
        test.eq(select(3, client.fetch("http://no-such-host.invalid/")), "not_found")
        local base = serve(function() return "NOT HTTP AT ALL\r\n\r\n" end)
        test.eq(select(3, client.fetch(base .. "/")), "invalid")
    end)

    test("bad arguments raise", function()
        test.raises(function() client.fetch(42) end, "URL")
        test.raises(function() client.fetch("ftp://example.com/") end, "http or https")
        test.raises(function() client.fetch("not a url") end, "URL")
        test.raises(function() client.fetch("http://x/", {colour = 1}) end, "unknown option 'colour'")
        test.raises(function() client.fetch("http://x/", {json = {}, body = "x"}) end, "one of")
        test.raises(function() client.fetch("http://x/", {headers = {X = "a\r\nb"}}) end, "CR, LF or NUL")
        test.raises(function() client.fetch("http://x/", {method = "GET POST"}) end, "method")
        test.raises(function() client.fetch("http://x/", {timeout = 0}) end, "timeout")
    end)
end)

test.describe("HTTPS", function()
    local function tls_serve(fn)
        local server = assert(tls.listen("127.0.0.1", 0, {cert = TLS .. "server.pem", key = TLS .. "server.key",
                                                          alpn = {"http/1.1"}}))
        local _, port = server:address()
        async.spawn({detached = true}, function()
            while true do
                local conn = server:accept()
                if not conn then return end
                async.spawn({detached = true}, function()
                    local request = raw.read_request(conn)
                    if request then conn:write(fn(request)) end
                    conn:shutdown("write")
                    conn:read_all({timeout = 2})
                    conn:close()
                end)
            end
        end)
        open[#open + 1] = function() server:close() end
        return ("https://localhost:%d"):format(port)
    end

    test("verified against the given CA; refused against the system's roots", function()
        local base = tls_serve(function() return raw.response(200, "secret") end)
        test.eq(assert(client.fetch(base .. "/", {tls = {ca = TLS .. "ca.pem"}})):body(), "secret")
        test.eq(select(3, client.fetch(base .. "/")), "certificate")
    end)

    test("a client configured once", function()
        local base = tls_serve(echo)
        local c = client.new({base_url = base, tls = {ca = TLS .. "ca.pem"}, headers = {["X-App"] = "notes"}})
        local got = assert(assert(c:fetch("/users")):json())
        test.eq({got.target, got.headers["x-app"]}, {"/users", "notes"})
        c:close()
    end)
end)

test.describe("without @std.async", function()
    test("a script that never loads async fetches, blocking", function()
        local fs = require("@std.fs")
        local process = require("@std.process")
        local env = require("@std.env")
        local base = serve(function() return raw.response(200, "blocking works") end)
        local dir = assert(fs.temp_dir())
        assert(fs.write(dir .. "/f.lua", ([[
local client = require("@std.http.client")
assert(not package.loaded["@std.async"])
local res = assert(client.fetch(%q))
print(res:body(), package.loaded["@std.async"] == nil)
]]):format(base .. "/")))
        local luna = os.getenv("LUNA") or assert(env.executable())
        local result = assert(process.run({luna, "run", dir .. "/f.lua"}, {timeout = 30}))
        test.eq(result.stdout, "blocking works\ttrue\n", result.stderr)
        fs.remove(dir, {recursive = true})
    end)
end)

test.describe("the pool", function()
    test("keep-alive connections are reused; a closed client keeps none", function()
        local base, state = serve(function() return raw.response(200, "ok") end)
        local c = client.new()
        for _ = 1, 5 do test.eq(assert(c:fetch(base .. "/")):body(), "ok") end
        test.eq(state.connections, 1)
        c:close()
        assert(c:fetch(base .. "/"))
        test.eq(state.connections, 2)
    end)

    test("a stream closed before its end is never reused", function()
        local base, state = serve(function() return raw.response(200, ("x"):rep(100000)) end)
        local c = client.new()
        local res = assert(c:fetch(base .. "/", {stream = true}))
        res:read(10)
        res:close()
        assert(c:fetch(base .. "/"))
        test.eq(state.connections, 2)
    end)

    test("a connection the server closed while idle is replaced, the request sent again", function()
        local base, state = serve(function(request, conn)
            conn:write(raw.response(200, request.target))
            return nil   -- the server hangs up after every answer, without saying so
        end)
        local c = client.new()
        test.eq(assert(c:fetch(base .. "/1")):body(), "/1")
        test.eq(assert(c:fetch(base .. "/2")):body(), "/2")
        test.eq(state.connections, 2)
    end)

    test("Connection: close is honored", function()
        local base, state = serve(function() return raw.response(200, "bye", {Connection = "close"}) end)
        local c = client.new()
        assert(c:fetch(base .. "/"))
        assert(c:fetch(base .. "/"))
        test.eq(state.connections, 2)
    end)
end)

test.describe("redirects", function()
    local function redirector(request)
        local code, rest = request.target:match("^/(%d+)(.*)$")
        if code then return raw.response(tonumber(code), "", {Location = rest ~= "" and rest or "/done"}) end
        return raw.response(200, json.encode({method = request.method, target = request.target,
                                              body = request.body, headers = request.headers}))
    end

    test("every code; POST becomes GET for 301, 302, 303; 307 and 308 keep it", function()
        local base = serve(redirector)
        for _, case in ipairs({{301, "GET", ""}, {302, "GET", ""}, {303, "GET", ""}, {307, "POST", "data"},
                               {308, "POST", "data"}}) do
            local res = assert(client.fetch(base .. "/" .. case[1], {method = "POST", body = "data"}))
            local got = assert(res:json())
            test.eq({res.redirected, res.url, got.method, got.body}, {true, base .. "/done", case[2], case[3]},
                    tostring(case[1]))
        end
    end)

    test("relative locations, chains, the limit, and redirects = 0", function()
        local base = serve(redirector)
        test.eq(assert(assert(client.fetch(base .. "/302/301/done2")):json()).target, "/done2")
        local _, message, code = client.fetch(base .. "/302/302/302/done", {redirects = 2})
        test.eq(code, "redirects")
        assert(message:find("2", 1, true), message)
        local res = assert(client.fetch(base .. "/302", {redirects = 0}))
        test.eq({res.status, res.headers.location, res.redirected}, {302, "/done", false})
    end)

    test("another origin gets no Authorization or Cookie", function()
        local other = serve(redirector)
        local base = serve(function(request)
            if request.target == "/away" then return raw.response(302, "", {Location = other .. "/done"}) end
            return redirector(request)
        end)
        local got = assert(assert(client.fetch(base .. "/away", {headers = {Authorization = "Bearer s",
                                                                            Cookie = "id=1", ["X-Keep"] = "k"}})):json())
        test.eq({got.headers.authorization, got.headers.cookie, got.headers["x-keep"]}, {nil, nil, "k"})
        got = assert(assert(client.fetch(base .. "/302", {headers = {Authorization = "Bearer s"}})):json())
        test.eq(got.headers.authorization, "Bearer s")
    end)

    test("a body that cannot be sent twice returns the 307 itself", function()
        local base = serve(redirector)
        local sent = false
        local res = assert(client.fetch(base .. "/307", {method = "POST", body = function()
            if sent then return nil end
            sent = true
            return "once"
        end}))
        test.eq(res.status, 307)
    end)
end)

test.describe("retries", function()
    test("idempotent requests are retried on the codes asked, then answered", function()
        local count = 0
        local base = serve(function()
            count = count + 1
            if count < 3 then return raw.response(503, "busy") end
            return raw.response(200, "at last")
        end)
        local res = assert(client.fetch(base .. "/", {retry = {max = 3, on = {503}, max_delay = 0.01}}))
        test.eq({res:body(), count}, {"at last", 3})
    end)

    test("a POST is not retried unless it carries an Idempotency-Key", function()
        local count = 0
        local base = serve(function()
            count = count + 1
            return raw.response(503, "busy")
        end)
        local retry = {max = 2, on = {503}, max_delay = 0.01}
        test.eq(assert(client.fetch(base .. "/", {method = "POST", body = "x", retry = retry})).status, 503)
        test.eq(count, 1)
        test.eq(assert(client.fetch(base .. "/", {method = "POST", body = "x", retry = retry,
                                                  headers = {["Idempotency-Key"] = "k1"}})).status, 503)
        test.eq(count, 4)
    end)

    test("network errors by code; Retry-After past max_delay stops", function()
        local server = assert(net.tcp.listen("127.0.0.1", 0))
        local _, port = server:address()
        server:close()
        local started = os.time()
        test.eq(select(3, client.fetch(("http://127.0.0.1:%d/"):format(port),
                                       {retry = {max = 2, on = {"refused"}, max_delay = 0.01}})), "refused")
        local count = 0
        local base = serve(function()
            count = count + 1
            return raw.response(429, "slow down", {["Retry-After"] = "3600"})
        end)
        test.eq(assert(client.fetch(base .. "/", {retry = {max = 3, on = {429}, max_delay = 1}})).status, 429)
        test.eq(count, 1)
        assert(os.time() - started < 5)
    end)

    test("bad retry options raise", function()
        test.raises(function() client.fetch("http://x/", {retry = {max = -1}}) end, "retry")
        test.raises(function() client.fetch("http://x/", {retry = {on = {"sometimes"}}}) end, "retry")
        test.raises(function() client.fetch("http://x/", {retry = {backoff = "random"}}) end, "backoff")
    end)
end)

local proxies = require("http_data.proxies")
local env = require("@std.env")

test.describe("proxies", function()
    test("an HTTP proxy forwards http URLs in absolute form, with credentials", function()
        local base = serve(echo)
        local proxy, state = proxies.http()
        open[#open + 1] = state.close
        local proxied = proxy:gsub("^http://", "http://ana:s3cret@")
        local got = assert(assert(client.fetch(base .. "/via?x=1", {proxy = proxied})):json())
        test.eq(got.target, "/via?x=1")
        test.eq(state.seen[1].line, "GET " .. base .. "/via?x=1")
        test.eq(state.seen[1].auth, "Basic YW5hOnMzY3JldA==")
    end)

    test("HTTPS through CONNECT; the certificate is still the origin's", function()
        local server = assert(tls.listen("127.0.0.1", 0, {cert = TLS .. "server.pem", key = TLS .. "server.key"}))
        local _, port = server:address()
        open[#open + 1] = function() server:close() end
        async.spawn({detached = true}, function()
            local conn = server:accept()
            if not conn then return end
            local request = raw.read_request(conn)
            conn:write(raw.response(200, "tunneled " .. request.target))
            conn:shutdown("write")
            conn:read_all({timeout = 2})
            conn:close()
        end)
        local proxy, state = proxies.http()
        open[#open + 1] = state.close
        local res = assert(client.fetch(("https://localhost:%d/secret"):format(port),
                                        {proxy = proxy, tls = {ca = TLS .. "ca.pem"}}))
        test.eq(res:body(), "tunneled /secret")
        test.eq(state.seen[1].line, ("CONNECT localhost:%d"):format(port))
    end)

    test("SOCKS5: names resolved by the proxy (socks5h) or here (socks5), with a password", function()
        local base = serve(echo)
        local port, state = proxies.socks5("ana", "pw")
        open[#open + 1] = state.close
        local origin = base:gsub("127%.0%.0%.1", "localhost")
        test.eq(assert(assert(client.fetch(origin .. "/s", {proxy = ("socks5h://ana:pw@127.0.0.1:%d"):format(port)})):json()).target,
                "/s")
        test.eq({state.seen[1].kind, state.seen[1].host, state.seen[1].user}, {3, "localhost", "ana"})
        assert(client.fetch(origin .. "/s", {proxy = ("socks5://ana:pw@127.0.0.1:%d"):format(port)}))
        test.eq({state.seen[2].kind, state.seen[2].host}, {1, "127.0.0.1"})
        local _, _, code = client.fetch(origin .. "/s", {proxy = ("socks5h://ana:wrong@127.0.0.1:%d"):format(port)})
        test.eq(code, "refused")
    end)

    test("from the environment, with NO_PROXY; never HTTP_PROXY under CGI", function()
        local base = serve(echo)
        local proxy, state = proxies.http()
        open[#open + 1] = state.close
        local saved = {}
        for _, name in ipairs({"HTTP_PROXY", "http_proxy", "NO_PROXY", "no_proxy", "REQUEST_METHOD", "ALL_PROXY",
                               "all_proxy"}) do
            saved[name] = os.getenv(name)
            env.unset(name)
        end
        env.set("HTTP_PROXY", proxy)
        assert(client.fetch(base .. "/1"))
        test.eq(#state.seen, 1)
        env.set("NO_PROXY", "example.com, 127.0.0.0/8")
        assert(client.fetch(base .. "/2"))
        test.eq(#state.seen, 1)
        env.unset("NO_PROXY")
        env.set("REQUEST_METHOD", "GET")
        assert(client.fetch(base .. "/3"))
        test.eq(#state.seen, 1)
        env.unset("REQUEST_METHOD")
        assert(client.fetch(base .. "/4", {proxy = false}))
        test.eq(#state.seen, 1)
        for name, value in pairs(saved) do env.set(name, value) end
        env.unset("HTTP_PROXY")
        if saved.HTTP_PROXY then env.set("HTTP_PROXY", saved.HTTP_PROXY) end
    end)

    test("bad proxies raise", function()
        test.raises(function() client.fetch("http://x/", {proxy = "ftp://p:1"}) end, "proxy")
        test.raises(function() client.fetch("http://x/", {proxy = 42}) end, "proxy")
    end)
end)

test.describe("Unix sockets and logs", function()
    test("every request of a client with unix goes to the socket", function()
        local fs = require("@std.fs")
        local dir = assert(fs.temp_dir())
        local listener = assert(net.unix.listen(dir .. "/api.sock"))
        local _, state = raw.start(echo, listener)
        open[#open + 1] = state.close
        local docker = client.new({unix = dir .. "/api.sock"})
        local got = assert(assert(docker:fetch("http://localhost/v1/containers")):json())
        test.eq({got.target, got.headers.host}, {"/v1/containers", "localhost"})
        fs.remove(dir, {recursive = true})
    end)

    test("a logger gets each request without secrets", function()
        local base = serve(function() return raw.response(201, "made") end)
        local records = {}
        local logger = {info = function(msg, fields) records[#records + 1] = {msg, fields} end}
        local c = client.new({log = logger})
        assert(c:fetch(base .. "/users?token=abc&page=2", {method = "POST", body = "x",
                                                          headers = {Authorization = "Bearer s3cret"}}))
        test.eq(#records, 1)
        local fields = records[1][2]
        test.eq({fields.method, fields.status, fields.url}, {"POST", 201, base .. "/users?token=…&page=…"})
        local text = require("@std.json").encode(records)
        test.eq({text:find("s3cret", 1, true), text:find("abc", 1, true)}, {nil, nil})
        test.raises(function() client.new({log = true}) end, "logger")
    end)
end)

test.describe("found by review", function()
    test("a pooled connection is only reused with the same TLS options", function()
        local server = assert(tls.listen("127.0.0.1", 0, {cert = TLS .. "server.pem", key = TLS .. "server.key"}))
        local _, port = server:address()
        open[#open + 1] = function() server:close() end
        async.spawn({detached = true}, function()
            while true do
                local conn = server:accept()
                if not conn then return end
                async.spawn({detached = true}, function()
                    while true do
                        local request = raw.read_request(conn)
                        if not request then break end
                        conn:write(raw.response(200, "secret"))
                    end
                    conn:close()
                end)
            end
        end)
        local c = client.new()
        local u = ("https://localhost:%d/"):format(port)
        test.eq(assert(c:fetch(u, {tls = {insecure = true}})):body(), "secret")
        test.eq(select(3, c:fetch(u)), "certificate")
    end)

    test("a POST is never sent twice after part of a response came", function()
        local posts = 0
        local base, state = serve(function(request, conn)
            if request.method == "POST" then
                posts = posts + 1
                conn:write("HTTP/1.1 200 OK\r\nContent-Le")
                return nil
            end
            return raw.response(200, "ok")
        end)
        local c = client.new()
        assert(c:fetch(base .. "/"))
        local res, _, code = c:fetch(base .. "/charge", {method = "POST", body = "amount=100"})
        test.eq({res, code, posts}, {nil, "closed", 1})
        test.eq(state.connections, 1)
    end)

    test("a 101 or a response with extra bytes never goes back to the pool", function()
        local base, state = serve(function(request, conn)
            if request.target == "/up" then
                conn:write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: x\r\nConnection: Upgrade\r\n\r\n")
                return nil
            end
            if request.target == "/extra" then return raw.response(200, "ok") .. "HTTP/1.1 200 OK\r\n\r\n" end
            return raw.response(200, request.target)
        end)
        local c = client.new()
        test.eq(assert(c:fetch(base .. "/up")).status, 101)
        test.eq(assert(c:fetch(base .. "/b")):body(), "/b")
        assert(c:fetch(base .. "/extra"))
        test.eq(assert(c:fetch(base .. "/c")):body(), "/c")
        test.eq(state.connections, 3)
    end)

    test("a proxy never sees the URL's credentials; a proxy setting without a scheme is http", function()
        local base = serve(echo)
        local proxy, state = proxies.http()
        open[#open + 1] = state.close
        local with_user = base:gsub("^http://", "http://alice:s3cret@")
        assert(client.fetch(with_user .. "/p", {proxy = proxy}))
        test.eq(state.seen[1].line, "GET " .. base .. "/p")
        local saved = os.getenv("HTTP_PROXY")
        env.set("HTTP_PROXY", (proxy:gsub("^http://", "")))
        assert(client.fetch(base .. "/q"))
        test.eq(#state.seen, 2)
        env.set("HTTP_PROXY", "https://proxy.invalid:443")
        test.eq(select(3, client.fetch(base .. "/r")), "invalid")
        if saved then env.set("HTTP_PROXY", saved) else env.unset("HTTP_PROXY") end
    end)
end)
