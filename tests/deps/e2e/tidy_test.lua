-- luna tidy and tidy --check, end to end.
package.path = "tests/deps/e2e/?.lua;" .. package.path
local fs = require("@std.fs")
local harness = require("harness")
local test = require("@std.test")

local h, dir, parent
test.before_each(function()
  h = harness.start()
  dir, parent = harness.project(h)
  assert(fs.write(dir .. "/src/main.lua",
    'local json = require("json")\nlocal inspect = require("inspect")\nprint(json, inspect)\n'))
  local r = harness.luna(h, { "add", "github.com/rxi/json.lua", "github.com/kikito/inspect.lua" }, { cwd = dir })
  assert(r.code == 0, r.stderr)
end)
test.after_each(function()
  h.stop()
  fs.remove(parent, { recursive = true })
end)

local function tidy(...)
  return harness.luna(h, { "tidy", ... }, { cwd = dir })
end

test("nothing to change: tidy and tidy --check agree and write nothing", function()
  local toml, lock = fs.read(dir .. "/Luna.toml"), fs.read(dir .. "/Luna.lock")
  local r = tidy("--check")
  test.eq({ r.code, r.stdout }, { 0, "" }, r.stderr)
  r = tidy()
  test.eq({ r.code, r.stdout }, { 0, "nothing to change\n" }, r.stderr)
  test.eq({ fs.read(dir .. "/Luna.toml"), fs.read(dir .. "/Luna.lock") }, { toml, lock })
end)

test("removing a require: --check fails before tidy and passes after; both files lose the dependency", function()
  assert(fs.write(dir .. "/src/main.lua", 'local json = require("json")\nprint(json)\n'))
  local r = tidy("--check")
  test.eq(r.code, 1)
  test.ok(r.stdout:find("- github.com/kikito/inspect.lua (nothing requires it)", 1, true), r.stdout)
  test.ok(fs.read(dir .. "/Luna.toml"):find("github.com/kikito/inspect.lua", 1, true), "--check writes nothing")
  r = tidy()
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("- github.com/kikito/inspect.lua", 1, true), r.stdout)
  test.ok(not fs.read(dir .. "/Luna.toml"):find("github.com/kikito/inspect.lua", 1, true))
  test.ok(not fs.read(dir .. "/Luna.lock"):find("github.com/kikito/inspect.lua", 1, true))
  test.eq(fs.exists(dir .. "/.luna/deps/github.com%2Fkikito%2Finspect.lua"), false)
  r = tidy("--check")
  test.eq({ r.code, r.stdout }, { 0, "" }, r.stderr)
end)

test("a required module no dependency gives is E1202 with the places and how to name a source; nothing is written",
  function()
    assert(fs.write(dir .. "/src/main.lua", 'require("json"); require("inspect"); require("strict")\n'))
    assert(fs.write(dir .. "/src/more.lua", 'require("strict")\n'))
    local lock = fs.read(dir .. "/Luna.lock")
    local r = tidy()
    test.eq(r.code, 1)
    test.ok(
      r.stderr:find("E1202", 1, true) and r.stderr:find("src/main.lua:1", 1, true) and
      r.stderr:find("src/more.lua:1", 1, true), r.stderr)
    test.ok(r.stderr:find("luna add <host>/<path>", 1, true), r.stderr)
    test.eq(fs.read(dir .. "/Luna.lock"), lock)
  end)

test("a direct dependency in Luna.toml that is not locked is resolved; its modules count", function()
  local toml = assert(fs.read(dir .. "/Luna.toml"))
  assert(fs.write(dir .. "/Luna.toml",
    (toml:gsub("\n%[dependencies%]", '\n[dependencies]\n"github.com/ana/notags" = { commit = "' ..
      require("hosts").commit("ana/notags", "HEAD") .. '" }', 1))))
  assert(fs.write(dir .. "/src/main.lua", 'require("json"); require("inspect"); require("notags")\n'))
  local r = tidy("--check")
  test.eq(r.code, 1, "offline, it cannot resolve: it says so")
  r = tidy()
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("+ github.com/ana/notags", 1, true), r.stdout)
  test.ok(fs.read(dir .. "/Luna.lock"):find("github.com/ana/notags", 1, true))
end)

test("files of other projects and dependencies are not the project's", function()
  assert(fs.write(dir .. "/fixture/Luna.toml", '[package]\nname = "f"\nversion = "0.1.0"\n', { parents = true }))
  assert(fs.write(dir .. "/fixture/a.lua", 'require("nothing_here")'))
  local r = tidy()
  test.eq(r.code, 0, r.stderr)
end)

test("a pinned tree that changed in the cache is E1203; --check reads the cache too", function()
  local lock = fs.read(dir .. "/Luna.lock")
  local tree = lock:match('name = "github.com/rxi/json.lua".-tree = "(h1:[^"]+)"')
  local safe = tree:gsub("^h1:", "h1-"):gsub("%+", "-"):gsub("/", "_"):gsub("=", "")
  local tree_dir = h.cache .. "/deps/" .. safe
  fs.chmod(tree_dir, "755")
  fs.chmod(tree_dir .. "/json.lua", "644")
  assert(fs.write(tree_dir .. "/json.lua", "return 'evil'"))
  for _, args in ipairs({ { "--check" }, {} }) do
    local r = tidy(unpack(args))
    test.eq(r.code, 1)
    test.ok(r.stderr:find("E1203", 1, true) and r.stderr:find(tree, 1, true), r.stderr)
  end
end)

test("outside a project: E0607", function()
  local r = harness.luna(h, { "tidy" }, { cwd = parent })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E0607", 1, true), r.stderr)
end)

test("an optional require, pcall(require, \"x\"), keeps its dependency (review finding M3)", function()
  assert(fs.write(dir .. "/src/main.lua",
    'local json = require("json")\nlocal ok, inspect = pcall(require, "inspect")\nprint(json, ok)\n'))
  local toml, lock = fs.read(dir .. "/Luna.toml"), fs.read(dir .. "/Luna.lock")
  local r = tidy("--check")
  test.eq({ r.code, r.stdout }, { 0, "" }, r.stderr)
  r = tidy()
  test.eq({ r.code, r.stdout }, { 0, "nothing to change\n" }, r.stderr)
  test.eq({ fs.read(dir .. "/Luna.toml"), fs.read(dir .. "/Luna.lock") }, { toml, lock })
end)

test("a require by a name luna cannot read: a warning with the places, nothing is removed", function()
  assert(fs.write(dir .. "/src/main.lua",
    'local json = require("json")\nlocal r = require\nlocal name = "inspect"\nprint(json, r(name))\n'))
  local toml, lock = fs.read(dir .. "/Luna.toml"), fs.read(dir .. "/Luna.lock")
  local r = tidy()
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stderr:find("W1201", 1, true) and r.stderr:find("src/main.lua:2", 1, true), r.stderr)
  test.ok(r.stderr:find("github.com/kikito/inspect.lua", 1, true),
    "the dependency it would have removed is listed as kept: " .. r.stderr)
  test.eq(r.stdout, "nothing to change\n")
  test.eq({ fs.read(dir .. "/Luna.toml"), fs.read(dir .. "/Luna.lock") }, { toml, lock })
  -- without the dynamic use, the same code removes it
  assert(fs.write(dir .. "/src/main.lua", 'local json = require("json")\nprint(json)\n'))
  r = tidy()
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("- github.com/kikito/inspect.lua", 1, true), r.stdout)
end)
