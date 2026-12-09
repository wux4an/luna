-- @std.http.server (internals/specs/std-http.md, "Server" and "Guarantees of a
-- server"): listening, routing answers, limits, timeouts, the graceful
-- shutdown, errors; through @std.http.client and through raw sockets for
-- what a well-behaved client never sends.
local async = require("@std.async")
local http = require("@std.http")
local client = require("@std.http.client")
local server = require("@std.http.server")
local net = require("@std.net")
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
    if not ok then
      failure = message
      ready:set()
    end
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
  local out = conn:read_all({ timeout = timeout or 5 })
  conn:close()
  return out
end

local function hello()
  local app = server.app()
  app:get("/", function(c) return c:text("hello, luna") end)
  app:post("/echo", function(c) return c:text("posted") end)
  app:get("/json", function(c) return c:status(201):json({ ok = true }) end)
  return app
end

test.describe("serving", function()
  test("a request and its answer; Date, Content-Length, Content-Type", function()
    local base = start(hello())
    local res = assert(client.fetch(base .. "/"))
    test.eq({ res.status, res:body(), res.headers["content-type"], res.headers["content-length"] },
      { 200, "hello, luna", "text/plain; charset=utf-8", "11" })
    assert(res.headers.date:find("GMT$"), res.headers.date)
    test.eq(res.headers.server, nil)
    res = assert(client.fetch(base .. "/json"))
    test.eq({ res.status, res:json() }, { 201, { ok = true } })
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
    test.eq({ res.status, res.headers.allow }, { 405, "POST" })
    res = assert(client.fetch(base .. "/", { method = "OPTIONS" }))
    test.eq({ res.status, res.headers.allow }, { 204, "GET, HEAD" })
    res = assert(client.fetch(base .. "/", { method = "HEAD" }))
    test.eq({ res.status, res:body(), res.headers["content-length"] }, { 200, "", "11" })
    local out = raw(port, "HEAD / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    test.eq(out:find("hello", 1, true), nil)
  end)

  test("errors: HTTP errors in JSON or text, bugs as a bare 500, a missing return", function()
    local app = server.app()
    app:get("/teapot", function() return http.error.new(418, "short and stout") end)
    app:get("/raised", function() error(http.error.forbidden("admins only")) end)
    app:get("/bug", function()
      local t = nil
      return t.x
    end)
    app:get("/forgot", function(c) c:text("oops") end)
    local base = start(app)
    local res = assert(client.fetch(base .. "/teapot"))
    test.eq({ res.status, res:body() }, { 418, "short and stout" })
    res = assert(client.fetch(base .. "/raised", { headers = { Accept = "application/json" } }))
    test.eq({ res.status, res:json() }, { 403, { error = "admins only" } })
    res = assert(client.fetch(base .. "/bug"))
    test.eq({ res.status, res:body() }, { 500, "Internal Server Error" })
    test.eq(assert(client.fetch(base .. "/forgot")).status, 500)
  end)

  test("on_error decides; one that fails is a bare 500", function()
    local app = server.app()
    app:get("/x", function() return http.error.not_found("nope") end)
    app:on_error(function(c, err) return c:status(err.status):json({ oops = err.message }) end)
    local base = start(app)
    test.eq(assert(client.fetch(base .. "/x")):json(), { oops = "nope" })
    test.eq(assert(client.fetch(base .. "/missing")):json(), { oops = "Not Found" })
    local broken = server.app()
    broken:get("/", function() return http.error.bad_request() end)
    broken:on_error(function() error("broken handler") end)
    test.eq(assert(client.fetch(start(broken) .. "/")).status, 500)
  end)

  test("over TLS and on a Unix socket", function()
    local base = start(hello(), { tls = { cert = TLS .. "server.pem", key = TLS .. "server.key" } })
    base = base:gsub("^http://127%.0%.0%.1", "https://localhost")
    test.eq(assert(client.fetch(base .. "/", { tls = { ca = TLS .. "ca.pem" } })):body(), "hello, luna")
    local fs = require("@std.fs")
    local dir = assert(fs.temp_dir())
    local app = hello()
    local ready = async.event()
    app:on("listen", function() ready:set() end)
    local task = async.spawn(function() assert(app:listen("unix:" .. dir .. "/s.sock")) end)
    ready:wait()
    local c = client.new({ unix = dir .. "/s.sock" })
    test.eq(assert(c:fetch("http://localhost/")):body(), "hello, luna")
    app:shutdown(1)
    task:wait()
    fs.remove(dir, { recursive = true })
  end)

  test("an address in use is an error; bad options raise", function()
    local _, port = start(hello())
    local ok, _, code = hello():listen(("127.0.0.1:%d"):format(port))
    test.eq({ ok, code }, { nil, "address_in_use" })
    test.raises(function() hello():listen("nowhere") end, "an address expected")
    test.raises(function() hello():listen(":0", { timeouts = { header = -1 } }) end, "timeouts.header")
    test.raises(function() hello():listen(":0", { colour = 1 }) end, "unknown option 'colour'")
  end)
end)

test.describe("limits", function()
  test("a long target is 414, long headers 431, a malformed request 400; the connection closes", function()
    local _, port = start(hello(), { limits = { url_bytes = 100, header_bytes = 1000 } })
    test.eq(raw(port, "GET /" .. ("a"):rep(200) .. " HTTP/1.1\r\nHost: x\r\n\r\n"):match("^HTTP/1.1 (%d+)"), "414")
    test.eq(raw(port, "GET / HTTP/1.1\r\nX: " .. ("v"):rep(2000) .. "\r\n\r\n"):match("^HTTP/1.1 (%d+)"), "431")
    test.eq(raw(port, "POST / HTTP/1.1\r\nContent-Length: 4\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n")
      :match("^HTTP/1.1 (%d+)"), "400")
    test.eq(raw(port, "GET / HTTP/1.1\r\nHost: x\r\nExpect: tea\r\n\r\n"):match("^HTTP/1.1 (%d+)"), "417")
  end)

  test("max_connections: the next waits for a place", function()
    local app = server.app()
    app:get("/slow", function(c)
      async.sleep(0.3)
      return c:text("done")
    end)
    local base = start(app, { max_connections = 1 })
    local started = time.monotonic()
    -- (Connection: close: an idle keep-alive connection holds its place)
    local close = { headers = { Connection = "close" } }
    local a, b = async.all(function() return client.fetch(base .. "/slow", close) end,
      function() return client.fetch(base .. "/slow", close) end)
    test.eq({ a:body(), b:body() }, { "done", "done" })
    assert(time.monotonic() - started >= 0.55, "the two requests went one after the other")
  end)
end)

test.describe("timeouts", function()
  test("a client that trickles its head is closed when the header timeout ends", function()
    local _, port = start(hello(), { timeouts = { header = 0.3 } })
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    local started = time.monotonic()
    conn:write("GET / HTTP/1.1\r\n")
    for _ = 1, 10 do
      async.sleep(0.05)
      if not conn:write("X: y\r\n") then break end
    end
    local out, message, code = conn:read_all({ timeout = 3 })
    test.eq(out, "", ("read_all: %s, %s"):format(tostring(message), tostring(code)))
    assert(time.monotonic() - started < 1.5)
    conn:close()
  end)

  test("an idle connection is closed after the idle timeout", function()
    local _, port = start(hello(), { timeouts = { idle = 0.2 } })
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write("GET / HTTP/1.1\r\nHost: x\r\n\r\n")
    local started = time.monotonic()
    local out = conn:read_all({ timeout = 3 })
    assert(out:find("hello, luna", 1, true))
    assert(time.monotonic() - started < 1.5)
    conn:close()
  end)
end)

test.describe("shutdown", function()
  test("a running request finishes; idle connections and listen end", function()
    local app = server.app()
    app:get("/slow", function(c)
      async.sleep(0.3)
      return c:text("finished")
    end)
    local base, port = start(app)
    local idle = assert(net.tcp.connect("127.0.0.1", port))
    local pending = async.spawn(function() return client.fetch(base .. "/slow") end)
    async.sleep(0.1)
    local stopped = async.spawn(function() app:shutdown(5) end)
    local res = assert(pending:wait())
    test.eq(res:body(), "finished")
    stopped:wait()
    test.eq(idle:read(1, { timeout = 2 }), nil)
    idle:close()
    local _, message, code = client.fetch(base .. "/slow")
    local direct, direct_message, direct_code = net.tcp.connect("127.0.0.1", port, { timeout = 3 })
    if direct then direct:close() end
    local _, _, unpooled = client.new({ pool = { per_host = 0 } }):fetch(base .. "/slow")
    test.eq(code, "refused", ("%s (a direct connect: %s, %s; a client with no pool: %s)"):format(tostring(message),
      tostring(direct_message), tostring(direct_code), tostring(unpooled)))
  end)
end)

local jar = require("@std.http.jar")

test.describe("apps together", function()
  test("mount: another app under a prefix, with its middlewares and errors", function()
    local admin = server.app()
    admin:use(function(c, next)
      local res = next()
      res.headers:set("X-Admin", "yes")
      return res
    end)
    admin:get("/users", function(c) return c:text("admin users at " .. c:path()) end)
    admin:on_error(function(c, err) return c:status(err.status):text("admin: " .. err.message) end)
    local app = server.app()
    app:get("/", function(c) return c:text("home") end)
    local mounted
    admin:on("mount", function(parent) mounted = parent end)
    app:mount("/admin", admin)
    test.eq(mounted, app)
    local base = start(app)
    local res = assert(client.fetch(base .. "/admin/users"))
    test.eq({ res:body(), res.headers["x-admin"] }, { "admin users at /users", "yes" })
    test.eq(assert(client.fetch(base .. "/admin/nope")):body(), "admin: Not Found")
    test.eq(assert(client.fetch(base .. "/")):body(), "home")
    test.eq(assert(client.fetch(base .. "/administrator")).status, 404)
  end)

  test("virtual hosts: one app per host, wildcards, 421 for the rest", function()
    local api, blog, site = server.app(), server.app(), server.app()
    api:get("/", function(c) return c:text("api") end)
    blog:get("/", function(c) return c:text("blog " .. c:hostname()) end)
    site:get("/", function(c) return c:text("site") end)
    local hosts = server.hosts({ ["api.example.com"] = api, ["*.blog.example"] = blog, ["*"] = site })
    local base = start(hosts)
    local function get(host) return assert(client.fetch(base .. "/", { headers = { Host = host } })):body() end
    test.eq({ get("api.example.com"), get("ana.blog.example:8080"), get("other.org") },
      { "api", "blog ana.blog.example", "site" })
    local strict = server.hosts({ ["api.example.com"] = api })
    local res = assert(client.fetch(start(strict) .. "/", { headers = { Host = "other.org" } }))
    test.eq(res.status, 421)
  end)
end)

test.describe("application options", function()
  test("server_header sends Server (the name, else luna) on every answer, never over a handler's own", function()
    local plain = hello()
    test.eq(plain:test({ path = "/" }).headers.server, nil)
    test.eq(plain:test({ path = "/missing" }).headers.server, nil)
    local named = server.app({ name = "notes", server_header = true })
    named:get("/", function(c) return c:text("ok") end)
    named:get("/own", function(c) return c:set_header("Server", "mine"):text("ok") end)
    named:get("/teapot", function() return http.error.new(418, "short and stout") end)
    test.eq({ named:test({ path = "/" }).headers.server, named:test({ path = "/own" }).headers.server },
      { "notes", "mine" })
    test.eq({ named:test({ path = "/teapot" }).headers.server, named:test({ path = "/missing" }).headers.server },
      { "notes", "notes" })
    local unnamed = server.app({ server_header = true })
    unnamed:get("/", function(c) return c:text("ok") end)
    test.eq(unnamed:test({ path = "/" }).headers.server, "luna")
    test.eq(server.app({ name = "notes", server_header = false }):test({ path = "/" }).headers.server, nil)
    -- over the wire, HTTP/1.1
    local base = start(named)
    test.eq(assert(client.fetch(base .. "/")).headers.server, "notes")
    -- a virtual host answers with its own app's setting
    local both = server.hosts({ ["a.example"] = named, ["*"] = hello() })
    test.eq(both:test({ path = "/", headers = { Host = "a.example" } }).headers.server, "notes")
    test.eq(both:test({ path = "/", headers = { Host = "b.example" } }).headers.server, nil)
  end)

  test("server_header over HTTP/2", function()
    local app = server.app({ name = "notes", server_header = true })
    app:get("/", function(c) return c:text("ok") end)
    local base = start(app, { http2 = "h2c" })
    local c = client.new({ http2 = "h2c" })
    local res = assert(c:fetch(base .. "/"))
    test.eq({ res.version, res.headers.server }, { "2", "notes" })
    c:close()
  end)

  test("methods: others get 501 before any middleware; the default takes the standard ones, TRACE off", function()
    local seen = 0
    local function counting()
      local app = server.app()
      app:use(function(_, next)
        seen = seen + 1
        return next()
      end)
      return app
    end
    local app = counting()
    app:all("/x", function(c) return c:text("x " .. c:method()) end)
    app:get("/", function(c) return c:text("home") end)
    for _, method in ipairs({ "GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS" }) do
      test.eq(app:test({ method = method, path = "/x" }).status, 200, method)
    end
    test.eq(seen, 7)
    local res = app:test({ method = "TRACE", path = "/x" })
    test.eq({ res.status, res.body_text, seen }, { 501, "Not Implemented", 7 })
    test.eq(app:test({ method = "PROPFIND", path = "/x" }).status, 501)
    -- a route added for another method makes the application take it
    app:add({ "PROPFIND" }, "/dav", function(c) return c:text("dav") end)
    test.eq(app:test({ method = "PROPFIND", path = "/dav" }).body_text, "dav")
    -- also when the route is in an application mounted under it, or in a group
    local sub = server.app()
    sub:add({ "REPORT" }, "/r", function(c) return c:text("report") end)
    app:mount("/sub", sub)
    test.eq(app:test({ method = "REPORT", path = "/sub/r" }).body_text, "report")
    app:group("/g"):add({ "MKCOL" }, "/c", function(c) return c:text("mkcol") end)
    test.eq(app:test({ method = "MKCOL", path = "/g/c" }).body_text, "mkcol")
    -- over the wire
    local base, port = start(app)
    test.eq(assert(client.fetch(base .. "/x", { method = "TRACE" })).status, 501)
    test.eq(raw(port, "TRACE / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"):match("^HTTP/1.1 (%d+)"), "501")
  end)

  test("methods: a list is the whole set", function()
    local app = server.app({ methods = { "GET", "POST" } })
    app:get("/", function(c) return c:text("home") end)
    app:post("/", function(c) return c:text("posted") end)
    app:put("/", function(c) return c:text("put") end)
    test.eq(app:test({ method = "GET", path = "/" }).status, 200)
    test.eq(app:test({ method = "POST", path = "/" }).status, 200)
    test.eq(app:test({ method = "PUT", path = "/" }).status, 501)
    test.eq(app:test({ method = "HEAD", path = "/" }).status, 501)
    test.eq(app:test({ method = "OPTIONS", path = "/" }).status, 501)
    -- the error is answered like any other (JSON when the client accepts it)
    local res = app:test({ method = "DELETE", path = "/", headers = { Accept = "application/json" } })
    test.eq({ res.status, res:json().error }, { 501, "Not Implemented" })
    local trace = server.app({ methods = { "GET", "TRACE" } })
    trace:add({ "TRACE" }, "/", function(c) return c:text("traced") end)
    test.eq(trace:test({ method = "TRACE", path = "/" }).body_text, "traced")
    -- HTTP/2 answers 501 too
    local _, h2 = start(app, { http2 = "h2c" })
    local c = client.new({ http2 = "h2c" })
    test.eq(assert(c:fetch(("http://127.0.0.1:%d/"):format(h2), { method = "PUT" })).status, 501)
    c:close()
  end)

  test("bad options raise; secret is not an option (keys belong to the middlewares)", function()
    test.raises(function() server.app({ secret = ("k"):rep(32) }) end, "unknown option 'secret'")
    test.raises(function() server.app({ methods = {} }) end, "methods")
    test.raises(function() server.app({ methods = { "get" } }) end, "upper-case")
    test.raises(function() server.app({ methods = "GET" }) end, "methods")
    test.raises(function() server.app({ server_header = "yes" }) end, "server_header: a boolean expected")
    test.raises(function() server.app({ stream_request_body = 1 }) end, "stream_request_body: a boolean expected")
    test.raises(function() server.app({ name = "a\r\nX: y", server_header = true }) end, "name")
  end)
end)

test.describe("app:test", function()
  test("no network: the same parser, middlewares and errors", function()
    local app = server.app()
    app:use(function(c, next)
      local r = next()
      r.headers:set("X-Seen", "1")
      return r
    end)
    app:post("/users", function(c)
      local user = c:json_body()
      return c:status(http.status.created):json({ name = user.name, page = c:query_int("page", 1) })
    end)
    local res = app:test({ method = "POST", path = "/users", query = { page = 2 }, json = { name = "Ana" } })
    test.eq({ res.status, res:json(), res.headers["content-type"], res.headers["x-seen"] },
      { 201, { name = "Ana", page = 2 }, "application/json; charset=utf-8", "1" })
    test.eq(app:test({ path = "/nope" }).status, 404)
    test.eq(app:test({ method = "GET", path = "/users" }).status, 405)
    res = app:test({ method = "POST", path = "/users", body = "{bad", headers = { ["Content-Type"] = "application/json" } })
    test.eq(res.status, 400)
  end)

  test("forms, a cookie jar across calls", function()
    local app = server.app()
    app:post("/login", function(c)
      c:set_cookie("session", c:form().user)
      return c:redirect("/me")
    end)
    app:get("/me", function(c) return c:text(c:cookie("session") or "nobody") end)
    local j = jar.new()
    local res = app:test({ method = "POST", path = "/login", form = { user = "ana" } }, { cookies = j })
    test.eq({ res.status, res.headers.location }, { 303, "/me" })
    test.eq(app:test({ path = "/me" }, { cookies = j }):text(), "ana")
    test.eq(app:test({ path = "/me" }):text(), "nobody")
  end)
end)

local schema = require("@std.schema")

test.describe("found by the server's review", function()
  test("a middleware under a prefix cannot be passed by case or percent-encoding; dot segments", function()
    local app = server.app()
    app:use("/api", function(c, next)
      if c:header("X-Key") ~= "k" then return http.error.unauthorized() end
      return next()
    end)
    app:get("/api/users", function(c) return c:text("secret") end)
    for _, path in ipairs({ "/api/users", "/API/users", "/%61pi/users", "/Api/users/", "/x/../api/users" }) do
      test.eq(app:test({ path = path }).status, 401, path)
    end
    test.eq(app:test({ path = "/../api/users" }).status, 400)
  end)

  test("the parent's middlewares run for a mounted app", function()
    local admin = server.app()
    admin:get("/users", function(c) return c:text("admin") end)
    local app = server.app()
    app:use(function(c, next)
      if c:header("X-Key") ~= "k" then return http.error.unauthorized() end
      return next()
    end)
    app:mount("/admin", admin)
    test.eq(app:test({ path = "/admin/users" }).status, 401)
    test.eq(app:test({ path = "/ADMIN/users", headers = { ["X-Key"] = "k" } }):body(), "admin")
  end)

  test("a stream that fails closes its connection and frees its place", function()
    local app = server.app()
    app:get("/s", function(c)
      return c:stream(function(write)
        write("a")
        error("boom")
      end)
    end)
    app:get("/ok", function(c) return c:text("ok") end)
    local base, port = start(app, { max_connections = 1 })
    for _ = 1, 3 do
      local conn = assert(net.tcp.connect("127.0.0.1", port))
      conn:write("GET /s HTTP/1.1\r\nHost: x\r\n\r\n")
      local all = conn:read_all({ timeout = 5 })
      assert(not all:find("0\r\n\r\n", 1, true), "a failed stream never looks complete")
      conn:close()
    end
    test.eq(assert(client.fetch(base .. "/ok", { timeout = 5 })):body(), "ok")
  end)

  test("silent clients do not shut HTTPS: handshakes run in the connections' tasks", function()
    local tls = require("@std.tls")
    local _, port = start(hello(),
      { tls = { cert = "tests/std/tls_data/server.pem", key = "tests/std/tls_data/server.key" } })
    local silent = {}
    for i = 1, 70 do silent[i] = assert(net.tcp.connect("127.0.0.1", port)) end
    local conn = assert(tls.connect("127.0.0.1", port, {
      hostname = "localhost",
      ca = "tests/std/tls_data/ca.pem",
      timeout = 5,
    }))
    conn:close()
    for _, s in ipairs(silent) do s:close() end
  end)

  test("framing: a final 1xx is refused; a stream to HTTP/1.0 closes the connection", function()
    local app = server.app()
    app:get("/one", function(c) return c:status(102):text("x") end)
    app:get("/s", function(c) return c:stream(function(write) write("abc") end) end)
    local _, port = start(app)
    test.eq(app:test({ path = "/one" }).status, 500)
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    conn:write("GET /s HTTP/1.0\r\nConnection: keep-alive\r\n\r\nGET /s HTTP/1.0\r\n\r\n")
    local all = conn:read_all({ timeout = 5 })
    conn:close()
    local _, responses = all:gsub("HTTP/1.1 200", "")
    test.eq(responses, 1)
    assert(all:find("Connection: close", 1, true), all)
  end)

  test("redirects never make //host; bind drops undeclared fields at every depth; ints stay exact", function()
    local app = server.app()
    app:get("/files/*", function(c) return c:text("f") end):name("files")
    app:get("/to", function(c) return c:redirect():route("files", { ["*"] = "/evil.com/x" }) end)
    app:get("/back", function(c) return c:redirect():back("/home") end)
    app:post("/bind", function(c)
      return c:json(c:bind(schema.table({
        profile = schema.table({ bio = schema.string() }),
        tags = schema.optional(schema.list(schema.table({ n = schema.string() }))),
      })))
    end)
    app:get("/n/:id", function(c) return c:json(c:param_int("id")) end)
    test.eq(app:test({ path = "/to" }).headers.location, "/files/evil.com/x")
    test.eq(app:test({ path = "/back", headers = { Referer = "http://localhost//evil.com/x" } }).headers.location,
      "/home")
    test.eq(app:test({
        method = "POST",
        path = "/bind",
        json = { profile = { bio = "x", role = "admin" }, tags = { { n = "a", admin = true } } },
      }):json(),
      { profile = { bio = "x" }, tags = { { n = "a" } } })
    test.eq(app:test({ path = "/n/9007199254740993" }).status, 400)
  end)

  test("send_file with a root and views never leave them", function()
    local fs = require("@std.fs")
    local dir = assert(fs.temp_dir())
    assert(fs.mkdir(dir .. "/files"))
    assert(fs.write(dir .. "/files/a.txt", "a"))
    assert(fs.write(dir .. "/secret.txt", "s"))
    assert(fs.mkdir(dir .. "/views"))
    local app = server.app({ views = dir .. "/views" })
    app:get("/f/*", function(c) return c:send_file(c:param("*"), { root = dir .. "/files" }) end)
    app:get("/v", function(c) return c:render("../secret.txt") end)
    test.eq(app:test({ path = "/f/a.txt" }):body(), "a")
    test.eq(app:test({ path = "/f/..%2Fsecret.txt" }).status, 404)
    test.eq(app:test({ path = "/v" }).status, 500)
    fs.remove(dir, { recursive = true })
  end)
end)
