-- luna bridge bundle: the scan, and a binary that serves a client (internals/specs/luna-bridge.md).
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local bridge = require("lib.bridge")
local bundle = require("luna.cmd.bridge.bundle")

test.describe("the scan", function()
  test("finds luna.std names and literal requires of @std modules", function()
    local found = {}
    bundle.scan_text([==[
      local db = luna.std.sqlite.open("x.db")
      local json = require("@std.json")
      local c = require('std.compress.gzip')
      local d = luna.std.path.join("a", "b")
      local ignored = luna.std.nothing.here
      -- require("@std.yaml") in a comment is not found
      --[[ luna.std.semver.parse("1.0.0") ]]
      local s = "-- not a comment: luna.std.toml.decode"
      local dynamic = require("@std." .. name)
      luna.std.http.server.new()
    ]==], found)
    local names = {}
    for name in pairs(found) do names[#names + 1] = name end
    table.sort(names)
    test.eq(names, { "compress.gzip", "http.server", "json", "path", "sqlite", "toml" })
  end)

  test("the entry names every module so the build links them", function()
    local text = bundle.entry({ "json", "sqlite" }, { "scores", "ui.deep" })
    test.ok(text:find('require("@std.json")', 1, true))
    test.ok(text:find('require("@std.sqlite")', 1, true))
    test.ok(text:find('require("ui.deep")', 1, true))
    test.ok(text:find('require("@std.bridge")', 1, true))
    test.ok(text:find("os.exit(bridge.main(arg))", 1, true))
    test.ok(assert(loadstring(text)))
  end)
end)

test("the binary serves a client, and auto prefers it", function()
  local files = {
    ["bridge/scores.lua"] = "return { top = function(n) return { 'ana', n = n } end }\n",
    ["game/main.lua"] = 'local luna = require("luna")\nprint(luna.std.json.encode({ a = 1 }))\n',
  }
  bridge.with(files, function(p)
    local build = assert(process.run({ bridge.LUNA, "bridge", "bundle" }, {
      cwd = p.root,
      clear_env = true,
      timeout = 280,
      env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") or false, LUNA_LANG = "en" },
    }))
    test.eq(build.code, 0, build.stderr .. build.stdout)
    test.ok(build.stdout:find("@std modules", 1, true), build.stdout)
    local binary
    for _, name in ipairs(fs.list(p.root .. "/luna/bin") or {}) do binary = p.root .. "/luna/bin/" .. name end
    test.ok(binary and fs.is_file(binary), "a binary in luna/bin")
    test.eq(fs.exists(p.root .. "/bridge/luna_bridge_entry.lua"), false)
    -- a client, with the binary found by the SDK's auto start (no LUNA in its environment)
    local result = p:engine([[
      local luna = require("luna")
      luna.config{ timeout = 60 }
      print(luna.std.json.encode({ ok = 1 }))
      print(luna.call("scores.top", 2).n)
      luna.close()
    ]], { vars = { LUNA = false, LUNA_BRIDGE_GRACE = "1" }, timeout = 90 })
    test.eq(result.code, 0, result.stderr)
    test.eq(result.stdout, '{"ok":1}\n2\n')
    local log = fs.read(p:dir() .. "/log") or ""
    test.ok(log:find("serving", 1, true), log)
    bridge.wait(function() return not fs.exists(p:dir()) end, "the bundled host to leave", 30)
  end)
end)
