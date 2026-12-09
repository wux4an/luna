-- luna bridge end to end (internals/specs/luna-bridge.md): a host as `luna bridge serve` and the stand-in
-- engine (a plain Lua 5.1) running the SDK as a stranger's code.
local fs = require("@std.fs")
local test = require("@std.test")
local bridge = require("lib.bridge")

local SCORES = [[
local M = {}
function M.top(n) return { "ana", "bo", n = n } end
function M.fail() error("boom from luna") end
function M.missing() return nil, "no such score", "not_found" end
function M.apply(fn, x) return fn(x) end
function M.twice(a) return a, a end
return M
]]

local UI = [[
local bridge = require("@std.bridge")
local M = {}
function M.add(a, b) return bridge.engine.add(a, b) end
function M.who() return bridge.client().id, bridge.client().engine end
function M.nested() return bridge.engine.inner() end
function M.engine_fail() return bridge.engine.explode() end
function M.nested_name() return bridge.engine.game.window.size() end
return M
]]

local function project(fn, files)
  local all = { ["bridge/scores.lua"] = SCORES, ["bridge/ui.lua"] = UI }
  for name, text in pairs(files or {}) do all[name] = text end
  bridge.with(all, fn)
end

test.describe("the host", function()
  test("serves a directory with a token, a connect pipe and nothing for others", function()
    project(function(p)
      p:serve()
      local dir = p:dir()
      if require("@std.env").os == "windows" then
        -- (no modes there, and a pipe is not a file of the directory: the pipe is named by it)
        local pipe = assert(fs.fifo(dir .. "/connect"))
        pipe:close()
      else
        test.eq(fs.stat(dir).mode, "700")
        test.eq(fs.stat(dir .. "/token").mode, "600")
        test.eq(fs.stat(dir .. "/connect").type, "fifo")
      end
      test.eq(#fs.read(dir .. "/token"), 32)
    end)
  end)

  test("a second serve for the same app exits 0", function()
    project(function(p)
      p:serve()
      local result = assert(require("@std.process").run({ bridge.LUNA, "bridge", "serve" },
        { cwd = p.root, env = p:vars(), clear_env = true, timeout = 20 }))
      test.eq(result.code, 0, result.stderr)
      test.ok(result.stdout:find("already", 1, true), result.stdout)
    end)
  end)

  test("a wrong token is dropped without an answer", function()
    project(function(p)
      p:serve()
      local connect = assert(fs.fifo(p:dir() .. "/connect"))
      connect:write("00000000000000000000000000000000 abcdef0123456789 Lua_5.1\n")
      bridge.wait(function() return (fs.read(p:dir() .. "/log") or ""):find("refused", 1, true) end, "the refusal")
      test.eq(fs.exists(p:dir() .. "/cabcdef0123456789.res"), false)
      connect:close()
    end)
  end)
end)

test.describe("the SDK", function()
  test("luna.std calls, require after setup, returns and raises both ways", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(luna.std.json.encode({ ok = true, list = { 1, 2, 3 } }))
        luna.setup()
        local json = require("@std.json")
        print(json.encode("é\n"))
        local data = json.decode('{"a":[1,2,{"b":null}]}')
        print(#data.a, data.a[3] ~= nil)
        print(luna.std.fs.read("/definitely/not/here"))
        local ok, err = pcall(luna.std.fs.read, 42)
        print(ok, err:sub(1, 7))
        local ok2, err2 = pcall(function() return luna.std.nothing.here() end)
        print(ok2, err2:sub(1, 7))
        print(luna.std.path.join("a", "b"))
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      local lines = {}
      for line in result.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line end
      test.eq(lines[1], '{"ok":true,"list":[1,2,3]}')
      test.eq(lines[2], '"é\\n"')
      test.eq(lines[3], "3\ttrue")
      test.ok(lines[4]:find("^nil\t.*not_found") or lines[4]:find("^nil\t.*\tnot_found"), lines[4])
      test.eq(lines[5], "false\t[luna] ")
      test.eq(lines[6], "false\t[luna] ")
      test.eq(lines[7], "a/b")
    end)
  end)

  test("handles: a sqlite connection lives in luna and is used by methods", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        local db = luna.std.sqlite.open(":memory:")
        print(type(db), tostring(db):match("^luna handle"))
        db:exec("CREATE TABLE scores (name TEXT, points INTEGER)")
        db:run("INSERT INTO scores VALUES (?, ?)", "ana", 10)
        db:run("INSERT INTO scores VALUES (?, ?)", "bo", 7)
        local rows = db:all("SELECT name, points FROM scores ORDER BY points DESC")
        print(#rows, rows[1].name, rows[1].points, rows[2].name)
        print(db:value("SELECT count(*) FROM scores"))
        print(db:close())
        print(pcall(function() return db:all("SELECT 1") end))
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      test.ok(result.stdout:find("table\tluna handle", 1, true), result.stdout)
      test.ok(result.stdout:find("2\tana\t10\tbo", 1, true), result.stdout)
      test.ok(result.stdout:find("\n2\n", 1, true), result.stdout)
      test.ok(result.stdout:find("false\t[luna] ", 1, true), result.stdout)
    end)
  end)

  test("luna.call, luna.run, and what luna returns", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        local top = luna.call("scores.top", 3)
        print(top[1], top[2], top.n)
        print(pcall(luna.call, "scores.fail"))
        print(luna.call("scores.missing"))
        print(luna.call("scores.twice", "x"))
        print(luna.run("local a, b = ... return a * b, 'ran'", 6, 7))
        print(luna.run("counter = (counter or 0) + 1; return counter"))
        print(luna.run("return counter"))
        print(pcall(luna.run, "this is not lua"))
        print(pcall(luna.call, "nothing.here"))
        print(pcall(luna.call, "../x.y"))
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      local out = result.stdout
      test.ok(out:find("ana\tbo\t3\n", 1, true), out)
      test.ok(out:find("false\t[luna] ", 1, true) and out:find("boom from luna", 1, true), out)
      test.ok(out:find("nil\tno such score\tnot_found\n", 1, true), out)
      test.ok(out:find("x\tx\n", 1, true), out)
      test.ok(out:find("42\tran\n", 1, true), out)
      test.ok(out:find("1\n1\n", 1, true), out)
    end)
  end)

  test("async jobs, update, and engine functions called by luna", function()
    project(function(p)
      p:serve()
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        luna.expose("add", function(a, b) return a + b end)
        luna.expose("inner", function() return luna.call("scores.twice", "in") end)
        luna.expose("explode", function() error("engine exploded") end)
        luna.expose("game.window.size", function() return 800, 600, { fullscreen = false } end)
        print(luna.call("ui.add", 2, 3))
        print(luna.call("ui.nested"))
        print(pcall(luna.call, "ui.engine_fail"))
        local w, h, flags = luna.call("ui.nested_name")
        print(w, h, flags.fullscreen)
        local id, version = luna.call("ui.who")
        print(#id, version)
        print(luna.call("scores.apply", function(x) return x * 2 end, 21))
        -- a job returns at once; update reads what has come
        local job = luna.async("scores.top", 1)
        local waited = 0
        while not job:done() do waited = waited + 1 end
        print("job", job:result() ~= nil)
        local job2 = luna.async(luna.std.path.join, "x", "y")
        print(job2:result())
        local job3 = luna.async("ui.add", 40, 2)
        luna.update()
        print(job3:result())
        luna.close()
      ]])
      test.eq(result.code, 0, result.stderr)
      local out = result.stdout
      test.ok(out:find("^5\n"), out)
      test.ok(out:find("in\tin\n", 1, true), out)
      test.ok(out:find("false\t[luna] ", 1, true) and out:find("engine exploded", 1, true), out)
      test.ok(out:find("800\t600\tfalse\n", 1, true), out)
      test.ok(out:find("16\tLua_5.1\n", 1, true), out)
      test.ok(out:find("\n42\njob\ttrue\nx/y\n42\n", 1, true), out)
    end)
  end)

  test("two clients of one app share the host and have separate boxes", function()
    project(function(p)
      p:serve()
      local a = p:engine_start([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print("a", luna.run("x = (x or 0) + 1; return x"))
        io.open("a.ready", "w"):close()
        while not io.open("b.done", "r") do end
        print("a again", luna.run("x = (x or 0) + 1; return x"))
        luna.close()
      ]], "a.lua")
      bridge.wait(function() return fs.exists(p.root .. "/a.ready") end, "the first client")
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print("b", luna.run("x = (x or 0) + 1; return x"))
        luna.close()
        io.open("b.done", "w"):close()
      ]], { name = "b.lua" })
      test.eq(result.code, 0, result.stderr)
      test.eq(result.stdout, "b\t1\n")
      local out = bridge.text(assert(a:wait(30)).stdout)
      test.ok(out:find("a\t1\n", 1, true) and out:find("a again\t2\n", 1, true), out)
      local log = fs.read(p:dir() .. "/log")
      local joined = 0
      for _ in log:gmatch("joined") do joined = joined + 1 end
      test.eq(joined, 2)
      test.eq(select(2, log:gsub("serving", "")), 1)
    end)
  end)

  test("auto starts the host, which leaves after its last client", function()
    project(function(p)
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ timeout = 30 }
        print(luna.std.path.join("p", "q"))
        luna.close()
      ]], { vars = { LUNA_BRIDGE_GRACE = "1" } })
      test.eq(result.code, 0, result.stderr)
      test.eq(result.stdout, "p/q\n")
      bridge.wait(function() return not fs.exists(p:dir()) end, "the host to leave", 30)
    end)
  end)

  test("an engine without io and os is refused with a clear error", function()
    project(function(p)
      local result = p:engine([[
        io, os = nil, nil
        print(pcall(require, "luna"))
      ]])
      test.ok(result.stdout:find("has no io and os", 1, true), result.stdout .. result.stderr)
    end)
  end)

  test("no host with attach is a clear error", function()
    project(function(p)
      local result = p:engine([[
        local luna = require("luna")
        luna.config{ server = "attach" }
        print(pcall(luna.call, "scores.top"))
      ]])
      test.ok(result.stdout:find("no luna host is running", 1, true), result.stdout .. result.stderr)
    end)
  end)
end)
