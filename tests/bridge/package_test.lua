-- Bridge packages (internals/specs/luna-bridge.md): `luna bridge add` puts a package in the project's mirror and
-- `luna.use("<package>/<module>")` loads its engine side. The package is served by the dependency tests' local
-- git host (nothing touches the internet) and the engine is the stand-in plain Lua.
package.path = "tests/deps/unit/?.lua;" .. package.path
local fs = require("@std.fs")
local hosts = require("hosts")
local process = require("@std.process")
local test = require("@std.test")
local bridge = require("lib.bridge")

-- The local git host is an @std.http server, and @std.net is not ported to Windows yet (internals/specs/release-pipeline.md).
if require("@std.env").os == "windows" then
  test.skip("bridge packages (skipped on Windows: the local git host needs @std.net)")
  return
end

local PACKAGE = {
  ["Luna.toml"] = '[package]\nname = "fixture_bridge"\nversion = "0.1.0"\n',
  ["src/fixture_bridge.lua"] = [[
local bridge = require("@std.bridge")
local M = {}
function M.double(x) return bridge.engine.fixture.double(x) end
return M
]],
  ["src/fixture_bridge/engine.lua"] = [[
local luna = ...
luna.expose("fixture.double", function(x) return x * 2 end)
return { loaded = true, sdk = luna }
]],
}

local UI = [[
local fixture = require("fixture_bridge")
local M = {}
function M.double(x) return fixture.double(x) end
return M
]]

local host
test.before_all(function()
  host = hosts.start({ repos = { ["ana/fixture_bridge"] = { head = PACKAGE, branch = "main" } } })
end)
test.after_all(function() host.stop() end)

-- `luna bridge add` in the project, against the local host.
local function add(p)
  return assert(process.run({ bridge.LUNA, "bridge", "add", "github.com/ana/fixture_bridge" }, {
    cwd = p.root,
    env = p:vars({ LUNA_DEPS_TEST_HOSTS = host.map(), HOME = p.cache }),
    clear_env = true,
    timeout = 120,
  }))
end

test("a bridge package: luna.use loads its engine side and its luna side calls it", function()
  bridge.with({ ["bridge/ui.lua"] = UI }, function(p)
    local added = add(p)
    test.eq(added.code, 0, added.stderr)
    test.ok(fs.is_file(p.root .. "/.luna/deps/github.com%2Fana%2Ffixture_bridge/fixture_bridge/engine.lua"))
    p:serve()
    local result = p:engine([[
      local luna = require("luna")
      luna.config{ server = "attach" }
      local pkg = luna.use("github.com/ana/fixture_bridge/fixture_bridge")
      print(pkg.loaded, pkg.sdk == luna, luna.use("github.com/ana/fixture_bridge/fixture_bridge") == pkg)
      print(luna.call("ui.double", 21))
      luna.close()
    ]])
    test.eq(result.code, 0, result.stderr)
    test.eq(result.stdout, "true\ttrue\ttrue\n42\n")
  end)
end)

test("luna.use refuses what is not a package and a module, and says what is missing", function()
  bridge.with({}, function(p)
    local result = p:engine([[
      local luna = require("luna")
      luna.config{ server = "attach" }
      for _, spec in ipairs({ "github.com/ana/x/../../../etc/passwd", "../x/y/z", "/github.com/a/b/c", "github.com/ana/x",
        "github.com/ana/fixture_bridge/fixture_bridge", 5 }) do
        local ok, err = pcall(luna.use, spec)
        print(ok, (tostring(err):gsub("%(looked for [^)]*%)", "(looked)")))
      end
    ]])
    test.eq(result.code, 0, result.stderr)
    local lines = {}
    for line in result.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line end
    test.eq(#lines, 6, result.stdout)
    for i = 1, 3 do
      test.ok(
        lines[i]:find("not a package name and a module", 1, true) or lines[i]:find("write <host>", 1, true), lines[i])
    end
    test.ok(lines[4]:find("write <host>", 1, true), lines[4])
    test.ok(lines[5]:find("luna bridge add", 1, true), lines[5])
    test.ok(lines[6]:find("a package and a module expected", 1, true), lines[6])
  end)
end)
