-- HTTP/2 (internals/specs/std-http.md, "HTTP/2"): one app answered alike over
-- HTTP/1.1, h2 (TLS, ALPN), h2c (prior knowledge) and app:test; many
-- requests on one connection; bodies both ways; streams; errors.
local async = require("@std.async")
local fs = require("@std.fs")
local http = require("@std.http")
local client = require("@std.http.client")
local server = require("@std.http.server")
local test = require("@std.test")
local time = require("@std.time")

local function time_now() return time.monotonic() end

local TLS = "tests/std/tls_data/"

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
  return port
end

local DIR = assert(fs.temp_dir())
test.after_all(function() fs.remove(DIR, { recursive = true }) end)
local BIG = ("0123456789abcdef"):rep(64 * 1024) -- 1 MiB
assert(fs.write(DIR .. "/big.bin", BIG))

local function the_app()
  local app = server.app({ stream_request_body = true })
  app:get("/", function(c) return c:json({ protocol = c:protocol(), host = c:hostname() }) end)
  app:post("/echo", function(c) return c:text(c:body()) end)
  app:post("/pieces", function(c)
    local body, size, pieces, digest = c:body_reader(), 0, 0, {}
    local piece = body:read(100000)
    while piece do
      size, pieces = size + #piece, pieces + 1
      digest[#digest + 1] = piece:sub(1, 1)
      piece = body:read(100000)
    end
    return c:json({ size = size, pieces = pieces, first = digest[1] })
  end)
  app:get("/big", function(c) return c:send_file(DIR .. "/big.bin") end)
  app:get("/stream", function(c)
    return c:stream(function(write) for i = 1, 3 do write(("part %d;"):format(i)) end end)
  end)
  app:get("/slow/:n", function(c)
    async.sleep(0.05)
    return c:text(c:param("n"))
  end)
  app:get("/teapot", function() return http.error.new(418, "short and stout") end)
  app:get("/bug", function() error("boom") end)
  return app
end

-- Each way to reach the app: a base URL and a client.
local function ways()
  local plain = start(the_app())
  local secure = start(the_app(), { tls = { cert = TLS .. "server.pem", key = TLS .. "server.key" } })
  local h2c = start(the_app(), { http2 = "h2c" })
  return {
    { name = "HTTP/1.1", base = ("http://127.0.0.1:%d"):format(plain), client = client.new(), protocol = "HTTP/1.1" },
    {
      name = "h2",
      base = ("https://localhost:%d"):format(secure),
      client = client.new({ tls = { ca = TLS .. "ca.pem" } }),
      protocol = "HTTP/2",
    },
    {
      name = "h2c",
      base = ("http://127.0.0.1:%d"):format(h2c),
      client = client.new({ http2 = "h2c" }),
      protocol = "HTTP/2",
    },
    {
      name = "HTTP/1.1 to an h2c server",
      base = ("http://127.0.0.1:%d"):format(h2c),
      client = client.new(),
      protocol = "HTTP/1.1",
    },
  }
end

test("the same answers over every protocol", function()
  for _, way in ipairs(ways()) do
    local c, base = way.client, way.base
    local res = assert(c:fetch(base .. "/"))
    test.eq({ res.status, res:json().protocol, res.version == "2" }, { 200, way.protocol, way.protocol == "HTTP/2" },
      way.name)
    test.eq(assert(c:fetch(base .. "/echo", { method = "POST", body = "payload" })):body(), "payload", way.name)
    test.eq(assert(c:fetch(base .. "/echo", { method = "POST", body = BIG })):body() == BIG, true, way.name)
    res = assert(c:fetch(base .. "/big"))
    test.eq({ res:body() == BIG, res.headers["content-length"] }, { true, tostring(#BIG) }, way.name)
    test.eq(assert(c:fetch(base .. "/stream")):body(), "part 1;part 2;part 3;", way.name)
    res = assert(c:fetch(base .. "/teapot"))
    test.eq({ res.status, res:body() }, { 418, "short and stout" }, way.name)
    test.eq(assert(c:fetch(base .. "/bug")).status, 500, way.name)
    test.eq(assert(c:fetch(base .. "/missing")).status, 404, way.name)
    res = assert(c:fetch(base .. "/big", { method = "HEAD" }))
    test.eq({ res:body(), res.headers["content-length"] }, { "", tostring(#BIG) }, way.name)
    c:close()
  end
end)

test("a streamed request body arrives in pieces over every protocol, within the body limit", function()
  for _, way in ipairs(ways()) do
    local c, base = way.client, way.base
    local res = assert(c:fetch(base .. "/pieces", { method = "POST", body = BIG }))
    local got = assert(res:json())
    test.eq({ got.size, got.first, got.pieces > 1 }, { #BIG, "0", true }, way.name)
    test.eq(assert(c:fetch(base .. "/pieces", { method = "POST", body = "" })):json().size, 0, way.name)
    -- a body from a source (no length: chunked on HTTP/1.1, DATA frames on HTTP/2)
    local parts, i = { ("a"):rep(70000), ("b"):rep(70000) }, 0
    res = assert(c:fetch(base .. "/pieces", {
      method = "POST",
      body = function()
        i = i + 1
        return parts[i]
      end,
    }))
    test.eq(assert(res:json()).size, 140000, way.name)
    c:close()
  end
  -- past the limit, the handler is answered with a 413 after it took what came before
  local app = server.app({ body_limit = "200KB", stream_request_body = true })
  local seen = 0
  app:post("/", function(c)
    local body = c:body_reader()
    seen = 0
    local piece = body:read()
    while piece do
      seen = seen + #piece
      piece = body:read()
    end
    return c:text(tostring(seen))
  end)
  local secure = start(app, { http2 = "h2c" })
  local c = client.new({ http2 = "h2c" })
  local base = ("http://127.0.0.1:%d/"):format(secure)
  test.eq(assert(c:fetch(base, { method = "POST", body = BIG:sub(1, 200 * 1024) })):body(), tostring(200 * 1024))
  local res = assert(c:fetch(base, { method = "POST", body = BIG }))
  test.eq(res.status, 413)
  assert(seen <= 200 * 1024, "the handler never saw more than the limit")
  -- the connection still serves other streams
  test.eq(assert(c:fetch(base, { method = "POST", body = "ok" })):body(), "2")
  c:close()
end)

test("many requests at once share one HTTP/2 connection", function()
  local app = the_app()
  local ports, opened = {}, 0
  app:use(function(c, nxt)
    local p = c._info.remote_port
    if not ports[p] then
      ports[p] = true
      opened = opened + 1
    end
    return nxt()
  end)
  local port = start(app, { tls = { cert = TLS .. "server.pem", key = TLS .. "server.key" } })
  local c = client.new({ tls = { ca = TLS .. "ca.pem" } })
  local base = ("https://localhost:%d"):format(port)
  local tasks = {}
  for i = 1, 20 do
    tasks[i] = async.spawn(function() return assert(c:fetch(base .. "/slow/" .. i)):body() end)
  end
  for i = 1, 20 do test.eq(tasks[i]:wait(), tostring(i)) end
  test.eq(opened, 1)
  c:close()
end)

test("ranges, SSE and a handler that fails mid-stream over HTTP/2", function()
  local app = the_app()
  app:get("/events", function(c)
    return c:sse(function(send)
      send({ event = "tick", data = "1" })
      send({ data = "2" })
    end)
  end)
  app:get("/broken", function(c)
    return c:stream(function(write)
      write("start;")
      error("gone")
    end)
  end)
  local port = start(app, { tls = { cert = TLS .. "server.pem", key = TLS .. "server.key" } })
  local c = client.new({ tls = { ca = TLS .. "ca.pem" } })
  local base = ("https://localhost:%d"):format(port)
  local res = assert(c:fetch(base .. "/big", { headers = { range = "bytes=16-31" } }))
  test.eq({ res.status, res:body() }, { 206, BIG:sub(17, 32) })
  res = assert(c:fetch(base .. "/events", { stream = true }))
  local first, second = res:event(), res:event()
  test.eq({ first.event, first.data, second.data }, { "tick", "1", "2" })
  res = assert(c:fetch(base .. "/broken", { stream = true }))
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
  local port = start(app, { tls = { cert = TLS .. "server.pem", key = TLS .. "server.key" } })
  local c = client.new({ tls = { ca = TLS .. "ca.pem" } })
  local real = assert(c:fetch(("https://localhost:%d/teapot"):format(port)))
  local fake = app:test({ path = "/teapot" })
  test.eq({ real.status, real:body() }, { fake.status, fake:body() })
  c:close()
end)

-- Raw frames: what a well-behaved client never sends.
test.describe("under attack", function()
  local core = require("@std.http.native.h2")
  local net = require("@std.net")

  test("rapid reset: handlers of reset streams are cancelled; no more than 100 run", function()
    local app = server.app()
    local running, peak, cancelled = 0, 0, 0
    app:get("/", function(c)
      running = running + 1
      if running > peak then peak = running end
      local ok, err = pcall(async.sleep, 3)
      running = running - 1
      if not ok then
        cancelled = cancelled + 1
        error(err, 0)
      end
      return c:text("x")
    end)
    local port = start(app, { http2 = "h2c" })
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    local sess = core.session("client", {})
    for _ = 1, 300 do
      local id = sess:submit_request({ ":method", "GET", ":path", "/", ":scheme", "http", ":authority", "x" }, nil)
      assert(conn:write((sess:pending())))
      sess:rst(id, 8)
      assert(conn:write((sess:pending())))
    end
    async.sleep(0.5)
    assert(peak <= 100, "at most 100 handlers at once, saw " .. peak)
    assert(cancelled > 0 and running == 0, ("reset streams' handlers stop (%d cancelled, %d running)"):format(
      cancelled, running))
    conn:close()
  end)

  local PREFACE = "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n" .. "\0\0\0\4\0\0\0\0\0"
  local PING = "\0\0\8\6\0\0\0\0\0" .. "12345678"

  -- Seconds until the server closes a connection that sends `step()` every
  -- 0.25 s (nil: still open after `limit`).
  local function closed_after(port, first, limit)
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    assert(conn:write(PREFACE .. (first or "")))
    local started = time_now()
    while time_now() - started < limit do
      async.sleep(0.25)
      if not conn:write(PING) then
        conn:close()
        return time_now() - started
      end
      local data, _, code = conn:read(65536, { timeout = 0.05 })
      if not data and code ~= "timeout" then
        conn:close()
        return time_now() - started
      end
    end
    conn:close()
    return nil
  end

  test("pings do not keep an idle connection open", function()
    local port = start(the_app(), { http2 = "h2c", timeouts = { idle = 1, header = 1 } })
    local seconds = closed_after(port, nil, 4)
    assert(seconds, "the connection stayed open")
  end)

  test("a header block that never ends is cut at the header timeout", function()
    local port = start(the_app(), { http2 = "h2c", timeouts = { idle = 30, header = 1 } })
    -- HEADERS on stream 1 without END_HEADERS: one byte of its block
    local seconds = closed_after(port, "\0\0\1\1\0\0\0\0\1" .. "\130", 4)
    assert(seconds, "the connection stayed open")
  end)

  test("a request with Host different from :authority is refused", function()
    local port = start(the_app(), { http2 = "h2c" })
    local conn = assert(net.tcp.connect("127.0.0.1", port))
    local sess = core.session("client", {})
    local id = sess:submit_request({ ":method", "GET", ":path", "/", ":scheme", "http", ":authority", "a.test",
      "host", "b.test" }, nil)
    assert(conn:write((sess:pending())))
    local reset
    for _ = 1, 20 do
      local data = conn:read(65536, { timeout = 2 })
      if not data then break end
      local events = assert(sess:feed(data))
      for _, e in ipairs(events) do
        if e[1] == "close" and e[2] == id then reset = e[3] end
      end
      if reset then break end
    end
    test.eq(reset, 1) -- PROTOCOL_ERROR
    conn:close()
  end)

  test("bodies a handler leaves unread give their window back", function()
    local app = the_app()
    app:post("/ignore", function(c) return c:text("ignored") end)
    local port = start(app, { tls = { cert = TLS .. "server.pem", key = TLS .. "server.key" } })
    local c = client.new({ tls = { ca = TLS .. "ca.pem" } })
    local base = ("https://localhost:%d"):format(port)
    local body = ("x"):rep(40000)
    for _ = 1, 5 do -- 200 KB unread, past the 64 KB connection window
      test.eq(assert(c:fetch(base .. "/ignore", { method = "POST", body = body, timeout = 5 })):body(), "ignored")
    end
    test.eq(assert(c:fetch(base .. "/echo", { method = "POST", body = body, timeout = 5 })):body(), body)
    c:close()
  end)
end)
