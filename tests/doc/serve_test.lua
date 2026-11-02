-- luna doc --serve (internals/specs/luna-doc.md): the site from memory on
-- localhost, a reload event naming the pages a change touched, a build
-- error at the top of every page until it is fixed, and an end on TERM.
-- Every read has a deadline.
local env = require("@std.env")
local fs = require("@std.fs")
local client = require("@std.http.client")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- A copy of the fixture project, given to `fn`.
local function with_copy(fn)
  local from = "tests/doc/fixtures/project"
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  for entry in fs.walk(from) do
    local target = dir .. "/" .. entry.path:sub(#from + 2)
    if entry.type == "dir" then assert(fs.mkdir(target, { parents = true })) end
    if entry.type == "file" then assert(fs.write(target, assert(fs.read(entry.path)))) end
  end
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

test("pages from memory, reloads that name what changed, errors in the page, an end on TERM", function()
  with_copy(function(dir)
    local port = 20000 + env.pid() % 20000
    local child = assert(process.spawn({ LUNA, "doc", "--serve", "--port", tostring(port) }, {
      cwd = dir,
      clear_env = true,
      env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") },
      stdout = "pipe",
      stderr = "capture",
      group = true,
    }))
    local ok, err = pcall(function()
      local line = child:lines(120)()
      local served = line and tonumber(line:match("localhost:(%d+)/"))
      test.ok(served and served >= port, tostring(line))
      local base = "http://127.0.0.1:" .. served
      local page = assert(client.fetch(base .. "/greet.html", { timeout = 30 }))
      test.eq(page.status, 200)
      local text = page:text()
      test.ok(text:find("Greets someone by name.", 1, true))
      test.ok(text:find('new EventSource("/_luna/events")', 1, true), "the reload script")
      test.eq(assert(client.fetch(base .. "/nope.html", { timeout = 30 })).status, 404)
      test.ok(assert(client.fetch(base .. "/_luna/site.css", { timeout = 30 })):text():find("--accent", 1, true))

      local events = assert(client.fetch(base .. "/_luna/events", { stream = true, timeout = 60 }))
      local source = assert(fs.read(dir .. "/src/greet.lua"))
      assert(fs.write(dir .. "/src/greet.lua", (source:gsub("Greets someone by name", "Greets anyone by name"))))
      local event = assert(events:event())
      test.eq(event.event, "reload")
      test.ok(event.data:find('"greet.html"', 1, true), event.data)
      test.ok(not event.data:find('"counter.html"', 1, true), "a page that did not change")
      test.ok(assert(client.fetch(base .. "/greet.html", { timeout = 30 })):text():find("Greets anyone", 1, true))

      assert(fs.write(dir .. "/src/greet.lua", "local x = = 1\n"))
      event = assert(events:event())
      test.ok(event.data:find('"all":true', 1, true), event.data)
      text = assert(client.fetch(base .. "/greet.html", { timeout = 30 })):text()
      test.ok(text:find("error[E0101]: src/greet.lua:1:", 1, true), text)
      assert(fs.write(dir .. "/src/greet.lua", source))
      event = assert(events:event())
      test.ok(event.data:find('"all":true', 1, true), event.data)
      test.ok(not assert(client.fetch(base .. "/greet.html", { timeout = 30 })):text():find('role="alert"', 1, true))
      events:close()
    end)
    child:kill("TERM")
    local result = child:wait(20)
    if not result then
      process.kill(-child.pid, "KILL")
      child:wait()
    end
    if not ok then error(err, 0) end
    test.ok(result, "it ended on TERM")
  end)
end)

test("a busy port: the next one, and its own URL; a first build that fails: its error on a page", function()
  with_copy(function(dir)
    local net = require("@std.net")
    local port = 20000 + (env.pid() + 7) % 20000
    local busy = assert(net.tcp.listen("127.0.0.1", port))
    assert(fs.write(dir .. "/Luna.toml", "[package]\nname = 1\n"))
    local child = assert(process.spawn({ LUNA, "doc", "--serve", "--port", tostring(port) }, {
      cwd = dir,
      clear_env = true,
      env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") },
      stdout = "pipe",
      stderr = "capture",
      group = true,
    }))
    local ok, err = pcall(function()
      local line = child:lines(120)()
      test.ok(line and line:find("localhost:" .. (port + 1) .. "/", 1, true), tostring(line))
      local res = assert(client.fetch("http://127.0.0.1:" .. (port + 1) .. "/greet.html", { timeout = 30 }))
      test.eq(res.status, 503)
      local text = res:text()
      test.ok(text:find('role="alert"', 1, true) and text:find("EventSource", 1, true), text)
    end)
    busy:close()
    child:kill("TERM")
    if not child:wait(20) then
      process.kill(-child.pid, "KILL")
      child:wait()
    end
    if not ok then error(err, 0) end
  end)
end)

test("only localhost is served: another Host gets 421", function()
  with_copy(function(dir)
    local port = 20000 + (env.pid() + 13) % 20000
    local child = assert(process.spawn({ LUNA, "doc", "--serve", "--port", tostring(port) }, {
      cwd = dir,
      clear_env = true,
      env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") },
      stdout = "pipe",
      stderr = "capture",
      group = true,
    }))
    local ok, err = pcall(function()
      local line = child:lines(120)()
      local served = assert(tonumber(line and line:match("localhost:(%d+)/")), tostring(line))
      local res = assert(client.fetch("http://127.0.0.1:" .. served .. "/greet.html",
        { timeout = 30, headers = { Host = "evil.example.com" } }))
      test.eq(res.status, 421)
      test.eq(assert(client.fetch("http://127.0.0.1:" .. served .. "/greet.html", { timeout = 30 })).status, 200)
    end)
    child:kill("TERM")
    if not child:wait(20) then
      process.kill(-child.pid, "KILL")
      child:wait()
    end
    if not ok then error(err, 0) end
  end)
end)

test("luna doc @std --serve: @std's reference, from its sources", function()
  local port = 20000 + (env.pid() + 29) % 20000
  local child = assert(process.spawn({ LUNA, "doc", "@std", "--serve", "--port", tostring(port) }, {
    clear_env = true,
    env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") },
    stdout = "pipe",
    stderr = "capture",
    group = true,
  }))
  local ok, err = pcall(function()
    local line = child:lines(300)()
    local served = assert(tonumber(line and line:match("localhost:(%d+)/")), tostring(line))
    local res = assert(client.fetch("http://127.0.0.1:" .. served .. "/std.fs.html", { timeout = 60 }))
    test.eq(res.status, 200)
    test.ok(res:text():find("fs.read", 1, true))
  end)
  child:kill("TERM")
  if not child:wait(20) then
    process.kill(-child.pid, "KILL")
    child:wait()
  end
  if not ok then error(err, 0) end
end)
