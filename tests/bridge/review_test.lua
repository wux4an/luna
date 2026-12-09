-- The findings of the reviews of luna bridge (internals/specs/luna-bridge.md): a host that dies, replies that cannot
-- be sent, data that looks like control tables, stale handles, liveness, clients that vanish, moved projects.
local host = require("@std.bridge.internal.host")
local wire = require("@std.bridge.internal.wire")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local bridge = require("lib.bridge")
local scaffold = require("luna.cmd.bridge.scaffold")

local FILES = {
  ["bridge/scores.lua"] = "local M = {}\nfunction M.top() return 1 end\nM.value = 5\nreturn M\n",
  ["bridge/broken.lua"] = 'error("load boom")\n',
}

local function project(fn) bridge.with(FILES, fn) end

local function lines(text)
  local out = {}
  for line in text:gmatch("[^\n]+") do out[#out + 1] = line end
  return out
end

test.describe("a host that is gone", function()
  test("a call after the host was killed raises, and the engine is not killed by SIGPIPE", function()
    project(function(p)
      local child = p:serve()
      local running = p:engine_start([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(luna.std.path.join("a", "b"))
        io.open("up", "w"):close()
        while not io.open("go", "r") do end
        print(pcall(luna.std.path.join, "a", "b"))
        print(pcall(luna.std.path.join, "a", "b"))
        print("still here")
      ]], "gone.lua")
      bridge.wait(function() return fs.exists(p.root .. "/up") end, "the client")
      child:kill("KILL")
      child:wait()
      assert(fs.write(p.root .. "/go", ""))
      local result = assert(running:wait(30))
      test.eq(result.code, 0, result.stdout .. result.stderr)
      test.ok(result.stdout:find("the host is gone", 1, true), result.stdout)
      test.ok(result.stdout:find("still here", 1, true), result.stdout)
    end)
  end)

  test("a host whose pid was reused is not alive (the start time differs)", function()
    local dir = assert(fs.temp_dir())
    local mine = env.pid()
    assert(fs.write(dir .. "/pid", mine .. " " .. host.starttime(mine)))
    test.eq(host.alive(dir), true)
    assert(fs.write(dir .. "/pid", mine .. " 1"))
    test.eq(host.alive(dir), false)
    assert(fs.write(dir .. "/pid", tostring(mine)))
    test.eq(host.alive(dir), false)
    fs.remove(dir, { recursive = true })
  end)

  test("three hosts started at once over a stale directory: exactly one serves", function()
    project(function(p)
      assert(fs.mkdir(p:dir(), { parents = true }))
      assert(fs.write(p:dir() .. "/pid", "999999 1"))
      local children = {}
      for i = 1, 3 do
        children[i] = assert(process.spawn({ bridge.LUNA, "bridge", "serve" }, {
          cwd = p.root, env = p:vars(), clear_env = true, stdin = "null", stdout = "pipe", stderr = "stdout", group = true,
        }))
        p.hosts[#p.hosts + 1] = children[i]
      end
      bridge.wait(function() return fs.exists(p:dir() .. "/token") end, "a host")
      -- the two that lost leave with 0
      local exited = 0
      bridge.wait(function()
        exited = 0
        for _, child in ipairs(children) do
          if not child:running() then exited = exited + 1 end
        end
        return exited == 2
      end, "two hosts to leave")
      local log = fs.read(p:dir() .. "/log")
      test.eq(select(2, log:gsub("serving", "")), 1)
    end)
  end)
end)

test.describe("what crosses", function()
  test("a reply that cannot be encoded is an error, not a hang", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(pcall(luna.run, "return string.rep('x', 17 * 1024 * 1024)"))
        luna.expose("big", function() return string.rep("x", 17 * 1024 * 1024) end)
        print(pcall(luna.run, "return pcall(require('@std.bridge').engine.big)"))
        print(luna.std.path.join("ok"))
        luna.close()
      ]], { timeout = 60 })
      test.eq(result.code, 0, result.stderr)
      local out = lines(result.stdout)
      test.ok(out[1]:find("^false\t%[luna%]"), result.stdout)
      test.ok(out[2]:find("^true\tfalse\t") or out[2]:find("^false\t"), result.stdout)
      test.eq(out[3], "ok")
    end)
  end)

  test("data that looks like control tables stays data, both ways", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        local d = luna.std.json.decode('{"__handle":3,"__callback":1,"__int64":"7","__luna":"handle"}')
        print(getmetatable(d) == nil, d.__handle, d.__callback, d.__int64, d.__luna)
        local e = luna.std.json.decode('{"__handle":3}')
        print(getmetatable(e) == nil, e.__handle)
        print(luna.std.json.encode({ __handle = 1 }))
        print(luna.std.json.encode({ __luna = "int64" }))
        local r = luna.run("local t = ... return t.__handle, t.__luna", { __handle = 9, __luna = "handle", id = 2 })
        print(r)
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      local out = lines(result.stdout)
      test.eq(out[1], "true\t3\t1\t7\thandle")
      test.eq(out[2], "true\t3")
      test.eq(out[3], '{"__handle":1}')
      test.eq(out[4], '{"__luna":"int64"}')
      test.eq(out[5], "9")
    end)
  end)

  test("int64 reaches the engine as a tagged value and goes back as an int64", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        local v = luna.run("return require('@std.int64')('9007199254740993')")
        print(type(v), tostring(v))
        print(luna.run("local x = ... return require('@std.int64').is(x), tostring(x)", v))
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      test.eq(result.stdout, "table\t9007199254740993\ntrue\t9007199254740993\n")
    end)
  end)

  test("trailing nils count", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(select("#", luna.run("return 1, nil")))
        print(select("#", luna.run("return nil, nil")))
        luna.expose("tail", function() return 1, nil end)
        print(select("#", luna.run("return require('@std.bridge').engine.tail()")))
        print(select("#", luna.run("return select('#', require('@std.bridge').engine.tail())")))
        print(luna.run("return select('#', require('@std.bridge').engine.tail())"))
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      test.eq(result.stdout, "2\n2\n2\n1\n2\n")
    end)
  end)

  test("a table key that cannot cross is a clear error", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(pcall(luna.run, "return 1", { [function() end] = 1 }))
        print(pcall(luna.run, "return 1", { [{}] = 1 }))
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      test.ok(result.stdout:find("cannot send a table key of type function", 1, true), result.stdout)
      test.ok(result.stdout:find("cannot send a table key of type table", 1, true), result.stdout)
    end)
  end)

  test("a handle of a closed connection never reaches the new one", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        local old = luna.std.sqlite.open(":memory:")
        luna.close()
        local new = luna.std.sqlite.open(":memory:")
        print(pcall(function() return old:close() end))
        print(pcall(function() return old:exec("SELECT 1") end))
        luna.release(old)
        print(pcall(function() return new:exec("CREATE TABLE t(a)") end))
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      local out = lines(result.stdout)
      test.ok(out[1]:find("handle of a closed connection", 1, true), result.stdout)
      test.ok(out[2]:find("handle of a closed connection", 1, true), result.stdout)
      test.ok(out[3]:find("^true"), result.stdout)
    end)
  end)
end)

test.describe("luna-side modules", function()
  test("a module that fails to load reports its error, and a value is not a function", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(pcall(luna.call, "broken.f"))
        print(pcall(luna.call, "scores.value"))
        print(pcall(luna.call, "scores.nothing"))
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      local out = lines(result.stdout)
      test.ok(out[1]:find("load boom", 1, true), result.stdout)
      test.ok(out[2]:find("not a function", 1, true), result.stdout)
      test.ok(out[3]:find("luna has no function scores.nothing", 1, true), result.stdout)
    end)
  end)

  test("an @std module the host does not hold says how to add it", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(pcall(luna.std.nothing.here))
        luna.close()
      ]])
      test.ok(result.stdout:find("@std.nothing", 1, true), result.stdout)
      test.ok(result.stdout:find("[bridge] std", 1, true), result.stdout)
    end)
  end)

  test("a box cannot require luna's own modules", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(luna.run("return pcall(require, 'luna.internal')"))
        print(luna.run("return pcall(require, 'luna.cmd.build.resolve')"))
        print(luna.run("return debug, io.popen, os.execute"))
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      test.ok(result.stdout:find("^false\t"), result.stdout)
      test.ok(result.stdout:find("\nfalse\t"), result.stdout)
      test.ok(result.stdout:find("\nnil\t"), result.stdout)
    end)
  end)
end)

test.describe("clients", function()
  test("a client that dies without bye is dropped and the host leaves", function()
    project(function(p)
      local child = p:serve({ "--detach" }, { LUNA_BRIDGE_GRACE = "1" })
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(luna.std.path.join("a", "b"))
        os.exit(0)
      ]])
      test.eq(result.code, 0, result.stderr)
      bridge.wait(function() return (fs.read(p:dir() .. "/log") or ""):find(" left", 1, true) end,
        "the client to be dropped", 30)
      bridge.wait(function() return not fs.exists(p:dir()) end, "the host to leave", 40)
      child:wait()
    end)
  end)

  test("malformed frames drop the client, not the host", function()
    project(function(p)
      p:serve()
      local dir = p:dir()
      local token = fs.read(dir .. "/token")
      local id = "0123456789abcdef"
      local connect = assert(fs.fifo(dir .. "/connect"))
      connect:write(("%s %s Lua_5.1 %d %s\n"):format(token, id, env.pid(), host.starttime(env.pid())))
      -- (a named pipe on Windows serves one client at a time: the hello's end is closed once it is said, as a real
      -- client's is, or the engine below could not reach the host)
      connect:close()
      bridge.wait(function() return fs.exists(dir .. "/c" .. id .. ".open") end, "the pipes")
      local req = assert(fs.fifo(dir .. "/c" .. id .. ".req"))
      req:write(assert(wire.frame("just a string")))
      bridge.wait(function() return (fs.read(dir .. "/log") or ""):find("bad message", 1, true) end, "the log line")
      req:close()
      local result = p:engine(
        'local luna = require("luna")\nluna.config{ server = "attach" }\nprint(luna.std.path.join("a"))')
      test.eq(result.stdout, "a\n", result.stderr)
    end)
  end)

  test("a moved project starts its host from where the SDK is", function()
    project(function(p)
      local moved = p.root .. "-moved"
      assert(fs.rename(p.root, moved))
      p.root = moved
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ timeout = 60 }
        print(luna.std.path.join("m", "n"))
        luna.close()
      ]], { vars = { LUNA_BRIDGE_GRACE = "1" }, timeout = 90 })
      test.eq(result.code, 0, result.stderr)
      test.eq(result.stdout, "m/n\n")
    end)
  end)

  test("waiting for a host is not a busy loop and honours the timeout", function()
    project(function(p)
      -- a directory whose host is alive (this process) but never makes a token
      assert(fs.mkdir(p:dir(), { parents = true }))
      assert(fs.write(p:dir() .. "/pid", env.pid() .. " " .. host.starttime(env.pid())))
      local started = os.time()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ timeout = 2, sleep = sleep }
        print(pcall(luna.std.path.join, "a"))
      ]], { timeout = 30 })
      local elapsed = os.time() - started
      -- (Project:close would kill the pid in this file: this process, so it goes before anything can fail)
      assert(fs.remove(p:dir() .. "/pid"))
      assert(fs.remove(p:dir(), { recursive = true }))
      test.eq(result.code, 0, result.stderr)
      test.ok(result.stdout:find("did not start", 1, true) or result.stdout:find("did not answer", 1, true),
        result.stdout)
      -- (the engine's own CPU time, as the system counts it: its os.clock is the wall time on Windows; the engine
      -- gives the SDK the sleep it has, as an engine on Windows should)
      -- (a busy loop would use all of the wait; the engine's start and what it runs to start a host cost a little)
      test.ok(result.cpu < result.duration / 4, ("the engine used %.2f s of CPU while it waited %.1f s"):format(
        result.cpu, result.duration))
      test.ok(elapsed <= 12)
    end)
  end)
end)

test.describe("the SDK's project", function()
  test("the baked directory is written whole, newlines and quotes included", function()
    local text = scaffold.sdk('/tmp/a"b\\c\nd')
    local luna = assert(loadstring(text))()
    test.eq(luna._baked, '/tmp/a"b\\c\nd')
  end)
end)

local function luna(cwd, args)
  local cmd = { bridge.LUNA }
  for _, arg in ipairs(args) do cmd[#cmd + 1] = arg end
  return assert(process.run(cmd, {
    cwd = cwd, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") or false, LUNA_LANG = "en" }, clear_env = true,
  }))
end

test.describe("luna bridge init, again", function()
  local toml = require("@std.toml")

  test("an indented [bridge] is found: nothing is added twice", function()
    local dir = assert(fs.realpath(assert(fs.temp_dir())))
    local before = '# mine\n[package]\nname = "g"\nversion = "1.0.0"\n\n  [bridge]\n  modules = "scripts"  # here\n'
    assert(fs.write(dir .. "/Luna.toml", before))
    local result = luna(dir, { "bridge", "init" })
    test.eq(result.code, 0, result.stderr)
    test.eq(fs.read(dir .. "/Luna.toml"), before)
    test.eq(toml.decode(before).bridge, { modules = "scripts" })
    fs.remove(dir, { recursive = true })
  end)

  test("a directory that does not exist is made", function()
    local dir = assert(fs.realpath(assert(fs.temp_dir())))
    local result = luna(dir, { "bridge", "init", "newgame" })
    test.eq(result.code, 0, result.stderr)
    test.ok(fs.is_file(dir .. "/newgame/luna/init.lua"))
    test.ok(fs.is_file(dir .. "/newgame/Luna.toml"))
    fs.remove(dir, { recursive = true })
  end)
end)
