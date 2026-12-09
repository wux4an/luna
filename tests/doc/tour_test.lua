-- luna --tour (internals/specs/luna-doc.md, decision 46): the prebuilt directory
-- lib/luna/docs/ served as it is on localhost; a missing directory is E0719.
-- The tests run a copy of luna in a temporary prefix with a small site, so
-- they do not depend on the installed documentation. Every read has a
-- deadline.
local brotli = require("@std.compress.brotli")
local gzip = require("@std.compress.gzip")
local env = require("@std.env")
local fs = require("@std.fs")
local client = require("@std.http.client")
local process = require("@std.process")
local test = require("@std.test")

-- @std.net is not ported to Windows yet (internals/specs/release-pipeline.md, phase 5b): what serves or fetches over a socket
-- is skipped there, with the reason in its name.
local function needs_net(name, fn)
  if env.os == "windows" then
    test.skip(name .. " (skipped on Windows: @std.net is not ported)", fn)
  else
    test(name, fn)
  end
end

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- A prefix (`<dir>/bin/luna` beside `<dir>/lib/luna/`) with a copy of luna,
-- given to `fn(prefix)`; `docs` is the files of lib/luna/docs/ (none: no
-- directory).
local function with_prefix(docs, fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.mkdir(dir .. "/lib/luna", { parents = true }))
  assert(fs.mkdir(dir .. "/bin", { parents = true }))
  assert(fs.copy(LUNA, dir .. "/bin/luna"))
  assert(fs.chmod(dir .. "/bin/luna", tonumber("755", 8)))
  for name, text in pairs(docs or {}) do
    assert(fs.write(dir .. "/lib/luna/docs/" .. name, text, { parents = true }))
  end
  assert(fs.write(dir .. "/lib/luna/secret.txt", "secret"))
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

local function tour(prefix)
  return assert(process.spawn({ prefix .. "/bin/luna", "--tour" }, {
    clear_env = true,
    env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") },
    stdout = "pipe",
    stderr = "capture",
    group = true,
  }))
end

local function stop(child)
  child:kill("TERM")
  local result = child:wait(20)
  if not result then
    process.kill(-child.pid, "KILL")
    child:wait()
  end
  return result
end

local SITE = {
  ["index.html"] = "<!doctype html><title>luna</title><p>home</p>",
  ["std.fs.html"] = "<!doctype html><p>fs.read</p>",
  ["_luna/site.css"] = "body { color: #111 }",
}

needs_net("--tour serves index.html, the pages and their types; 404 for the rest; ends on TERM", function()
  with_prefix(SITE, function(prefix)
    local child = tour(prefix)
    local ok, err = pcall(function()
      local line = child:lines(60)()
      local port = assert(tonumber(line and line:match("localhost:(%d+)/")), tostring(line))
      test.ok(port >= 4242 and port <= 4262, "port 4242 and up to 20 more: " .. port)
      local base = "http://127.0.0.1:" .. port
      local home = assert(client.fetch(base .. "/", { timeout = 30 }))
      test.eq(home.status, 200)
      test.ok(home:text():find("<p>home</p>", 1, true))
      test.ok(not home:text():find("EventSource", 1, true), "no reload script")
      local page = assert(client.fetch(base .. "/std.fs.html", { timeout = 30 }))
      test.eq(page.status, 200)
      test.ok((page.headers["content-type"] or ""):find("text/html", 1, true))
      local css = assert(client.fetch(base .. "/_luna/site.css", { timeout = 30 }))
      test.eq(css.status, 200)
      test.ok((css.headers["content-type"] or ""):find("text/css", 1, true))
      test.eq(assert(client.fetch(base .. "/nope.html", { timeout = 30 })).status, 404)
      test.eq(assert(client.fetch(base .. "/_luna/", { timeout = 30 })).status, 404)
      -- Nothing outside the directory.
      for _, path in ipairs({ "/../secret.txt", "/%2e%2e/secret.txt", "/a/../../secret.txt" }) do
        local res = assert(client.fetch(base .. path, { timeout = 30 }))
        test.ok(res.status == 404 or res.status == 400, path .. ": " .. res.status)
        test.ok(not res:text():find("TOPSECRET-BODY", 1, true), path)
      end
      -- Only localhost.
      test.eq(assert(client.fetch(base .. "/", { timeout = 30, headers = { Host = "evil.example.com" } })).status, 421)
    end)
    local result = stop(child)
    if not ok then error(err, 0) end
    test.ok(result, "it ended on TERM")
  end)
end)

needs_net("--tour takes the next port when 4242 is busy", function()
  with_prefix(SITE, function(prefix)
    local net = require("@std.net")
    local busy = net.tcp.listen("127.0.0.1", 4242)
    local child = tour(prefix)
    local ok, err = pcall(function()
      local line = child:lines(60)()
      local port = assert(tonumber(line and line:match("localhost:(%d+)/")), tostring(line))
      test.ok(port ~= 4242 or not busy, "not the busy port: " .. port)
      test.eq(assert(client.fetch("http://127.0.0.1:" .. port .. "/", { timeout = 30 })).status, 200)
    end)
    if busy then busy:close() end
    stop(child)
    if not ok then error(err, 0) end
  end)
end)

test("--tour without lib/luna/docs: E0719, says to run xmake, and serves nothing", function()
  with_prefix(nil, function(prefix)
    local r = assert(process.run({ prefix .. "/bin/luna", "--tour" }, { clear_env = true, timeout = 60 }))
    test.eq(r.code, 1)
    test.ok(r.stderr:find("E0719", 1, true), r.stderr)
    test.ok(r.stderr:find("xmake", 1, true), r.stderr)
    test.ok(r.stderr:find(assert(fs.realpath(prefix)) .. "/lib/luna/docs", 1, true),
      "it names the directory: " .. r.stderr)
  end)
end)

test("--tour is listed in luna's help next to --explain", function()
  local r = assert(process.run({ LUNA, "--help" }, { clear_env = true }))
  test.ok(r.stdout:find("--explain", 1, true) and r.stdout:find("--tour", 1, true), r.stdout)
end)

local PAGE = "<!doctype html><title>luna</title><p>" .. ("compressed page. "):rep(200) .. "</p>"
local STORED = {
  ["index.html.br"] = brotli.compress(PAGE),
  ["std.fs.html.gz"] = gzip.compress(PAGE),
  ["_luna/site.css.br"] = brotli.compress("body { color: #111 }"),
  ["notes.md"] = "# plain notes",
  ["sub/index.html.br"] = brotli.compress("<p>sub</p>"),
}

needs_net("--tour serves a site stored as .br/.gz: as it is when the client takes it, else decompressed", function()
  with_prefix(STORED, function(prefix)
    local child = tour(prefix)
    local ok, err = pcall(function()
      local line = child:lines(60)()
      local port = assert(tonumber(line and line:match("localhost:(%d+)/")), tostring(line))
      local base = "http://127.0.0.1:" .. port
      local function get(path, accept)
        local headers = accept and { ["Accept-Encoding"] = accept } or nil
        return assert(client.fetch(base .. path, { timeout = 30, decompress = false, headers = headers }))
      end
      -- br accepted: the stored bytes.
      local r = get("/", "gzip, br")
      test.eq(r.status, 200)
      test.eq(r.headers["content-encoding"], "br")
      test.ok((r.headers["vary"] or ""):find("Accept-Encoding", 1, true), "Vary")
      test.ok((r.headers["content-type"] or ""):find("text/html", 1, true), "the type of the name without .br")
      test.eq(r:body(), STORED["index.html.br"])
      -- Nothing sent: the plain page.
      r = get("/")
      test.eq(r.status, 200)
      test.eq(r.headers["content-encoding"], nil)
      test.ok((r.headers["vary"] or ""):find("Accept-Encoding", 1, true), "Vary also when decompressed")
      test.eq(r:text(), PAGE)
      -- q=0 refuses; gzip-only clients get the plain bytes from a .br file.
      r = get("/index.html", "br;q=0, gzip")
      test.eq(r.headers["content-encoding"], nil)
      test.eq(r:text(), PAGE)
      -- A .gz file: gzip as it is, plain for br-only.
      r = get("/std.fs.html", "gzip")
      test.eq(r.headers["content-encoding"], "gzip")
      test.eq(r:body(), STORED["std.fs.html.gz"])
      r = get("/std.fs.html", "br")
      test.eq(r.headers["content-encoding"], nil)
      test.eq(r:text(), PAGE)
      -- The type comes from the name without the suffix.
      r = get("/_luna/site.css", "br")
      test.ok((r.headers["content-type"] or ""):find("text/css", 1, true))
      test.eq(r.headers["content-encoding"], "br")
      -- A file as it is has no Content-Encoding; a directory gives its index.
      r = get("/notes.md", "br")
      test.eq(r.status, 200)
      test.eq(r.headers["content-encoding"], nil)
      test.eq(r:text(), "# plain notes")
      test.eq(get("/sub", "identity"):text(), "<p>sub</p>")
      test.eq(get("/sub/").status, 200)
      -- The protections hold for stored files too.
      test.eq(get("/nope.html", "br").status, 404)
      for _, path in ipairs({ "/../secret.txt", "/%2e%2e/secret.txt", "/a/../../secret.txt" }) do
        local res = get(path, "br")
        test.ok(res.status == 404 or res.status == 400, path .. ": " .. res.status)
      end
      test.eq(assert(client.fetch(base .. "/", { timeout = 30, headers = { Host = "evil.example.com" } })).status, 421)
    end)
    stop(child)
    if not ok then error(err, 0) end
  end)
end)

test("serve.accepts reads Accept-Encoding", function()
  local serve = require("luna.cmd.doc.serve")
  test.ok(serve.accepts("gzip, deflate, br", "br"))
  test.ok(serve.accepts("br;q=0.5", "br"))
  test.ok(not serve.accepts("br;q=0", "br"))
  test.ok(not serve.accepts("gzip", "br"))
  test.ok(not serve.accepts(nil, "gzip"))
  test.ok(not serve.accepts("identity", "gzip"))
end)
