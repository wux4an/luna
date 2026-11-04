-- @std.http.server's context, the request side (internals/specs/std-http.md,
-- "The context"): the URL, the client's address under trust rules,
-- parameters, query, headers, cookies, negotiation, bodies, binding,
-- forms and uploads.
local async = require("@std.async")
local http = require("@std.http")
local client = require("@std.http.client")
local mw = require("@std.http.middleware")
local server = require("@std.http.server")
local net = require("@std.net")
local schema = require("@std.schema")
local test = require("@std.test")
local time = require("@std.time")

local running = {}
test.after_each(function()
  for _, stop in ipairs(running) do stop() end
  running = {}
end)

local function start(app, opts)
  local ready, port = async.event(), nil
  app:on("listen", function(info)
    port = info.addresses[1].port
    ready:set()
  end)
  local task = async.spawn(function() assert(app:listen("127.0.0.1:0", opts)) end)
  ready:wait()
  running[#running + 1] = function()
    app:shutdown(1)
    task:wait()
  end
  return ("http://127.0.0.1:%d"):format(port), port
end

-- An app with one route answering `fn(c)` as JSON.
local function probe(method, path, fn, opts)
  local app = server.app(opts and opts.app)
  app:add({ method }, path, function(c) return c:json(fn(c)) end)
  return start(app, opts and opts.listen)
end

test.describe("the request", function()
  test("method, path, URLs, protocol, scheme, host and port", function()
    local base, port = probe("GET", "/a/:b", function(c)
      return { c:method(), c:path(), c:original_url(), c:full_url(), c:base_url(), c:protocol(), c:scheme(),
        c:secure(), c:host(), c:hostname(), c:port(), c:route().path }
    end)
    local got = assert(assert(client.fetch(base .. "/a/x%20y?q=1")):json())
    test.eq(got, { "GET", "/a/x%20y", "/a/x%20y?q=1", base .. "/a/x%20y?q=1", base, "HTTP/1.1", "http", false,
      "127.0.0.1:" .. port, "127.0.0.1", port, "/a/:b" })
  end)

  test("user agent, referer, xhr, local, subdomains", function()
    local base = probe("GET", "/", function(c)
      return { c:user_agent(), c:referer(), c:xhr(), c:is_from_local(), c:subdomains(), c:subdomains(1) }
    end)
    local got = assert(assert(client.fetch(base .. "/", {
      headers = {
        Host = "tobi.ferrets.example.com",
        ["User-Agent"] = "probe",
        Referer = "https://x/",
        ["X-Requested-With"] = "XMLHttpRequest",
      },
    })):json())
    test.eq(got, { "probe", "https://x/", true, true, { "tobi", "ferrets" }, { "tobi", "ferrets", "example" } })
  end)
end)

test.describe("the client's address", function()
  test("the peer's address unless a trusted proxy says otherwise", function()
    local base = probe("GET", "/", function(c) return { c:ip(), c:ips(), c:scheme() } end)
    local spoof = { headers = { ["X-Forwarded-For"] = "6.6.6.6", ["X-Forwarded-Proto"] = "https" } }
    test.eq(assert(assert(client.fetch(base .. "/", spoof)):json()), { "127.0.0.1", {}, "http" })
    base = probe("GET", "/", function(c) return { c:ip(), c:ips(), c:scheme() } end,
      { listen = { proxy = { trusted = { "127.0.0.0/8", "10.0.0.0/8" }, header = "X-Forwarded-For" } } })
    local chain = { headers = { ["X-Forwarded-For"] = "6.6.6.6, 203.0.113.9, 10.1.2.3", ["X-Forwarded-Proto"] = "https" } }
    test.eq(assert(assert(client.fetch(base .. "/", chain)):json()),
      { "203.0.113.9", { "6.6.6.6", "203.0.113.9", "10.1.2.3" }, "https" })
    local junk = { headers = { ["X-Forwarded-For"] = "not an address" } }
    test.eq(assert(assert(client.fetch(base .. "/", junk)):json())[1], "127.0.0.1")
  end)

  test("X-Real-IP from a trusted proxy", function()
    local base = probe("GET", "/", function(c) return { c:ip() } end,
      { listen = { proxy = { trusted = { "127.0.0.1" }, header = "X-Real-IP" } } })
    test.eq(assert(assert(client.fetch(base .. "/", { headers = { ["X-Real-IP"] = "198.51.100.7" } })):json()),
      { "198.51.100.7" })
  end)
end)

test.describe("parameters, query, headers, cookies", function()
  test("typed parameters; malformed is 400, absent the default", function()
    local base = probe("GET", "/n/:id/:f?", function(c)
      return { c:param("id"), c:param_int("id"), c:param("f", "none"), c:param_float("f", 1.5) }
    end)
    test.eq(assert(assert(client.fetch(base .. "/n/42")):json()), { "42", 42, "none", 1.5 })
    local res = assert(client.fetch(base .. "/n/x"))
    test.eq(res.status, 400)
    assert(res:body():find("param 'id'", 1, true), res:body())
  end)

  test("query values, typed, repeated; headers and cookies", function()
    local base = probe("GET", "/", function(c)
      return { c:query("q", ""), c:query_int("page", 1), c:query_bool("all", false), c:queries().tag,
        c:header("X-Token"), c:headers()["x-token"], c:cookie("session"), c:cookies() }
    end)
    local got = assert(assert(client.fetch(base .. "/?q=lua+http&page=3&all=true&tag=a&tag=b",
      { headers = { ["X-Token"] = "t", Cookie = "session=abc; theme=dark" } })):json())
    test.eq(got, { "lua http", 3, true, { "a", "b" }, "t", "t", "abc", { session = "abc", theme = "dark" } })
    test.eq(assert(client.fetch(base .. "/?page=two")).status, 400)
    test.eq(assert(client.fetch(base .. "/?all=maybe")).status, 400)
  end)
end)

test.describe("negotiation", function()
  test("accepts, is, media type and charset", function()
    local base = probe("POST", "/", function(c)
      return { c:accepts("json", "html"), c:accepts_encodings("br", "gzip"), c:accepts_languages("es", "en"),
        c:is("json"), c:is("form"), c:media_type(), c:charset() }
    end)
    local got = assert(assert(client.fetch(base .. "/", {
      method = "POST",
      body = "{}",
      headers = {
        Accept = "text/html;q=0.5, application/json",
        ["Accept-Encoding"] = "gzip",
        ["Accept-Language"] = "es-PA, es",
        ["Content-Type"] = "application/json; charset=UTF-8",
      },
    })):json())
    test.eq(got, { "json", "gzip", "es", true, false, "application/json", "utf-8" })
  end)

  test("format: one answer per type; 406 when none fits", function()
    local app = server.app()
    app:get("/", function(c)
      return c:format({
        json = function() return c:json({ name = "Ana" }) end,
        html = function() return c:html("<b>Ana</b>") end,
      })
    end)
    local base = start(app)
    test.eq(assert(client.fetch(base .. "/", { headers = { Accept = "application/json" } })):body(), '{"name":"Ana"}')
    test.eq(assert(client.fetch(base .. "/", { headers = { Accept = "text/html" } })):body(), "<b>Ana</b>")
    test.eq(assert(client.fetch(base .. "/", { headers = { Accept = "*/*" } })):body(), "<b>Ana</b>")
    test.eq(assert(client.fetch(base .. "/", { headers = { Accept = "image/png" } })).status, 406)
  end)
end)

test.describe("bodies", function()
  test("body, json_body; a malformed JSON body is 400", function()
    local base = probe("POST", "/", function(c) return { c:body(), c:json_body() } end)
    test.eq(assert(assert(client.fetch(base .. "/", { method = "POST", json = { a = 1 } })):json()),
      { '{"a":1}', { a = 1 } })
    test.eq(assert(client.fetch(base .. "/", { method = "POST", body = "{nope" })).status, 400)
  end)

  test("the body limit: 413 by Content-Length and by what arrives", function()
    local base, port = probe("POST", "/", function(c) return { #c:body() } end, { app = { body_limit = 100 } })
    test.eq(assert(client.fetch(base .. "/", { method = "POST", body = ("x"):rep(100) })):json(), { 100 })
    test.eq(assert(client.fetch(base .. "/", { method = "POST", body = ("x"):rep(101) })).status, 413)
    local parts, i = { ("x"):rep(60), ("x"):rep(60) }, 0
    test.eq(assert(client.fetch(base .. "/", {
        method = "POST",
        body = function()
          i = i + 1
          return parts[i]
        end,
      })).status,
      413)
    -- Expect: 100-continue with a body too large: refused before it is sent
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write("POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 1000\r\nExpect: 100-continue\r\n\r\n")
    test.eq(conn:read_line({ timeout = 5 }), "HTTP/1.1 413 Content Too Large")
    conn:close()
  end)

  test("Expect: 100-continue is answered when the handler reads the body", function()
    local _, port = probe("POST", "/", function(c) return { c:body() } end)
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write("POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\nExpect: 100-continue\r\n\r\n")
    test.eq(conn:read_line({ timeout = 5 }), "HTTP/1.1 100 Continue")
    test.eq(conn:read_line({ timeout = 5 }), "")
    conn:write("hello")
    test.eq(conn:read_line({ timeout = 5 }), "HTTP/1.1 200 OK")
    conn:close()
  end)

  test("bind: from the body by type, from the query, from all; 422 with every error", function()
    local NewUser = schema.table({ name = schema.string({ min = 1 }), age = schema.optional(schema.integer()) })
    local app = server.app()
    app:post("/users", function(c) return c:json(c:bind(NewUser)) end)
    app:get("/search", function(c)
      return c:json(c:bind(schema.table({ q = schema.string(), page = schema.string({ default = "1" }) }),
        { from = "query" }))
    end)
    app:post("/all/:name", function(c) return c:json(c:bind(NewUser, { from = "all" })) end)
    local base = start(app)
    test.eq(assert(client.fetch(base .. "/users", { method = "POST", json = { name = "Ana", age = 30, extra = 1 } }))
      :json(),
      { name = "Ana", age = 30 })
    test.eq(assert(client.fetch(base .. "/users", { method = "POST", form = { name = "Bo" } })):json(), { name = "Bo" })
    local res = assert(client.fetch(base .. "/users", {
      method = "POST",
      json = { name = "" },
      headers = { Accept = "application/json" },
    }))
    test.eq(res.status, 422)
    local details = assert(res:json()).details
    test.eq(details[1].path, "name")
    test.eq(assert(client.fetch(base .. "/search?q=lua")):json(), { q = "lua", page = "1" })
    test.eq(assert(client.fetch(base .. "/all/Cy", { method = "POST", json = { age = 3 } })):json(),
      { name = "Cy", age = 3 })
  end)

  test("forms and uploads; files are removed after the request", function()
    local fs = require("@std.fs")
    local saved
    local app = server.app()
    app:post("/up", function(c)
      local f = c:form_file("avatar")
      saved = f.path
      return c:json({
        fields = c:form(),
        name = f.filename,
        size = f.size,
        body = f:read(),
        count = #c:form_files("avatar"),
      })
    end)
    local base = start(app)
    local big = ("z"):rep(2 * 1024 * 1024)
    local got = assert(assert(client.fetch(base .. "/up", {
      method = "POST",
      multipart = {
        title = "hi", avatar = { filename = "me.png", content = big } },
    })):json())
    test.eq({ got.fields, got.name, got.size, #got.body, got.count }, { { title = "hi" }, "me.png", #big, #big, 1 })
    assert(saved, "a 2 MiB file went to disk")
    test.eq(fs.exists(saved), false)
    local res = assert(client.fetch(base .. "/up", {
      method = "POST",
      body = "plain",
      headers = { ["Content-Type"] = "text/plain" },
    }))
    test.eq(res.status, 400)
  end)
end)

-- A request body in the pieces a client chose, in chunked framing.
local function chunked(...)
  local out = {}
  for _, piece in ipairs({ ... }) do out[#out + 1] = ("%x\r\n%s\r\n"):format(#piece, piece) end
  out[#out + 1] = "0\r\n\r\n"
  return table.concat(out)
end

local POST_CHUNKED = "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n"

-- The pieces of a streamed body, as a handler reads them, and what it
-- saw before an error.
local function drain(c, size)
  local body, pieces = c:body_reader(), {}
  local piece = body:read(size)
  while piece do
    pieces[#pieces + 1] = piece
    piece = body:read(size)
  end
  return pieces
end

test.describe("a streamed request body (stream_request_body)", function()
  test("c:body_reader needs the option; a body is read once, whole or in pieces", function()
    local plain = server.app()
    plain:post("/", function(c)
      local ok, err = pcall(c.body_reader, c)
      return c:text(tostring(ok) .. ": " .. tostring(err))
    end)
    local res = plain:test({ method = "POST", path = "/", body = "x" })
    test.eq(res.body_text:find("stream_request_body = true", 1, true) ~= nil, true, res.body_text)

    local app = server.app({ stream_request_body = true })
    app:post("/whole-then-stream", function(c)
      local body = c:body()
      local ok, err = pcall(c.body_reader, c)
      return c:text(body .. ":" .. tostring(ok) .. ":" .. tostring(err):match("already read"))
    end)
    app:post("/stream-then-whole", function(c)
      local reader = c:body_reader()
      local again = c:body_reader()
      local ok, err = pcall(c.body, c)
      return c:text(tostring(reader == again) .. ":" .. tostring(ok) .. ":" .. tostring(err):match("already read"))
    end)
    test.eq(app:test({ method = "POST", path = "/whole-then-stream", body = "abc" }).body_text, "abc:false:already read")
    test.eq(app:test({ method = "POST", path = "/stream-then-whole", body = "abc" }).body_text,
      "true:false:already read")
  end)

  test("read(n) gives at most n bytes and chunks() what is left; nil at the end; no body is an empty stream", function()
    local app = server.app({ stream_request_body = true })
    app:post("/", function(c)
      local body = c:body_reader()
      local got = { body:read(3), body:read(2) }
      local rest = body:chunks()
      got[#got + 1] = rest()
      got[#got + 1] = rest() == nil
      got[#got + 1] = body:read() == nil
      return c:json(got)
    end)
    app:get("/empty", function(c)
      local body = c:body_reader()
      return c:json({ empty = body:read() == nil and body:chunks()() == nil })
    end)
    app:post("/bad", function(c)
      local ok, err = pcall(function() return c:body_reader():read(0) end)
      return c:text(tostring(ok) .. (tostring(err):match("positive whole number") and "n must be positive" or err))
    end)
    test.eq(app:test({ method = "POST", path = "/", body = "abcdefgh" }):json(), { "abc", "de", "fgh", true, true })
    test.eq(app:test({ path = "/empty" }):json(), { empty = true })
    test.eq(app:test({ method = "POST", path = "/bad", body = "x" }).body_text, "falsen must be positive")
  end)

  test("a body arrives in pieces over a real connection, and the handler has them before the rest is sent", function()
    local app = server.app({ stream_request_body = true })
    local first = async.event()
    local early
    app:post("/", function(c)
      local body = c:body_reader()
      early = body:read()
      first:set()
      local size = #early
      local piece = body:read()
      while piece do
        size = size + #piece
        piece = body:read()
      end
      return c:text(("%s+%d"):format(early, size))
    end)
    local _, port = start(app)
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write(POST_CHUNKED .. "\r\n" .. "5\r\nhello\r\n")
    async.timeout(5, function() first:wait() end)
    test.eq(early, "hello")
    conn:write("6\r\n world\r\n0\r\n\r\n")
    local out = conn:read_all({ timeout = 5 })
    conn:close()
    test.eq(out:match("\r\n\r\n(.*)$"), "hello+11")
  end)

  test("the body limit holds while it streams: by Content-Length, by chunks, and per route", function()
    local app = server.app({ body_limit = 100, stream_request_body = true })
    local seen
    app:post("/", function(c)
      local body = c:body_reader()
      seen = 0
      local piece = body:read(10)
      while piece do
        seen = seen + #piece
        piece = body:read(10)
      end
      return c:text(tostring(seen))
    end)
    app:post("/slow-start", function(c)
      -- Content-Length is checked before anything is read
      local ok, err = pcall(c.body_reader, c)
      return c:text(tostring(ok) .. tostring(http.error.is(err) and err.status))
    end)
    app:post("/small", mw.body_limit("10B"), function(c) return c:text(tostring(#table.concat(drain(c, 4)))) end)
    local base, port = start(app)
    local function post(path, body) return assert(client.fetch(base .. path, { method = "POST", body = body })) end
    test.eq(post("/", ("x"):rep(100)):body(), "100")
    test.eq(post("/", ("x"):rep(101)).status, 413)
    test.eq(post("/slow-start", ("x"):rep(101)):body(), "false413")
    test.eq({ post("/small", ("x"):rep(10)):body(), post("/small", ("x"):rep(11)).status }, { "10", 413 })
    -- by what arrives (chunked: no Content-Length), after the handler took the first pieces
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write(POST_CHUNKED .. "\r\n" .. chunked(("x"):rep(60), ("x"):rep(60)))
    test.eq(conn:read_line({ timeout = 5 }), "HTTP/1.1 413 Content Too Large")
    conn:close()
    test.eq(seen, 60)
    -- the same through app:test
    test.eq(app:test({ method = "POST", path = "/", body = ("x"):rep(101) }).status, 413)
    test.eq(app:test({ method = "POST", path = "/", body = ("x"):rep(100) }).body_text, "100")
  end)

  test("Expect: 100-continue is answered at the first read, not when the reader is made", function()
    local app = server.app({ stream_request_body = true })
    app:post("/", function(c) return c:text(table.concat(drain(c))) end)
    app:post("/ignore", function(c)
      c:body_reader()
      return c:text("not read")
    end)
    local _, port = start(app)
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write("POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\nExpect: 100-continue\r\n\r\n")
    test.eq(conn:read_line({ timeout = 5 }), "HTTP/1.1 100 Continue")
    test.eq(conn:read_line({ timeout = 5 }), "")
    conn:write("hello")
    test.eq(conn:read_line({ timeout = 5 }), "HTTP/1.1 200 OK")
    conn:close()
    conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write("POST /ignore HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\nExpect: 100-continue\r\n\r\n")
    test.eq(conn:read_line({ timeout = 5 }), "HTTP/1.1 200 OK")
    conn:close()
  end)

  test("a body that stops arriving is a 408, while the handler's own work is not waiting", function()
    local app = server.app({ stream_request_body = true })
    app:post("/", function(c)
      local body = c:body_reader()
      local first = body:read(5)
      async.sleep(0.6) -- longer than the read timeout: the peer is not to blame
      return c:text(first .. table.concat(drain(c)))
    end)
    local _, port = start(app, { timeouts = { read = 0.3 } })
    -- the whole body is already here when the handler wakes up
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write(POST_CHUNKED .. "\r\n" .. chunked("hello", "world"))
    local out = conn:read_all({ timeout = 5 })
    conn:close()
    test.eq({ out:match("^HTTP/1.1 (%d+)"), out:match("\r\n\r\n(.*)$") }, { "200", "helloworld" })
    -- a client that sends a byte and goes quiet
    conn = assert(net.tcp.connect("127.0.0.1", port))
    local started = time.monotonic()
    conn:write("POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 10\r\n\r\nhello")
    test.eq(conn:read_line({ timeout = 5 }), "HTTP/1.1 408 Request Timeout")
    assert(time.monotonic() - started < 3)
    conn:close()
  end)
end)

test.describe("errors in handlers", function()
  test("http errors raised from deep inside are answered", function()
    local base = probe("GET", "/", function() error(http.error.conflict("taken")) end)
    local res = assert(client.fetch(base .. "/"))
    test.eq({ res.status, res:body() }, { 409, "taken" })
  end)
end)

test.describe("found by the server's review", function()
  test("an X-Forwarded-For entry that does not parse is not skipped; ip:port is read; Proto is the rightmost", function()
    local base = probe("GET", "/", function(c) return { c:ip(), c:scheme() } end,
      { listen = { proxy = { trusted = { "127.0.0.1" } } } })
    local function get(xff, proto)
      return assert(assert(client.fetch(base .. "/", {
        headers = {
          ["X-Forwarded-For"] = xff,
          ["X-Forwarded-Proto"] = proto,
        },
      })):json())
    end
    test.eq(get("6.6.6.6, 5.5.5.5:4711", "https, http"), { "5.5.5.5", "http" })
    test.eq(get("6.6.6.6, unknown", "http"), { "127.0.0.1", "http" })
    test.eq(get("[2001:db8::1]:443", "https"), { "2001:db8::1", "https" })
  end)
end)
