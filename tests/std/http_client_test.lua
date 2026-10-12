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
