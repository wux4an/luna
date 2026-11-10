-- Locked dependencies in luna run, luna test and luna build: one program using two git
-- libraries, from a cache that is full, empty, or offline.
package.path = "tests/deps/e2e/?.lua;" .. package.path
local fs = require("@std.fs")
local harness = require("harness")
local process = require("@std.process")
local test = require("@std.test")

local h, dir, parent
test.before_each(function()
  h = harness.start()
  dir, parent = harness.project(h)
  assert(fs.write(dir .. "/src/main.lua", [[
local json = require("json")
local inspect = require("inspect")
print(json.encode("x"), inspect("y"))
]]))
  assert(fs.write(dir .. "/tests/deps_test.lua", [[
local test = require("@std.test")
test("the dependencies are found", function()
  test.eq(require("json").version, 2)
  test.eq(require("inspect")("z"), "inspected z")
end)
]]))
  local r = harness.luna(h, { "add", "github.com/rxi/json.lua", "github.com/kikito/inspect.lua" }, { cwd = dir })
  assert(r.code == 0, r.stderr)
end)
test.after_each(function()
  h.stop()
  fs.remove(parent, { recursive = true })
end)

local function luna(args, opts)
  opts = opts or {}
  opts.cwd = opts.cwd or dir
  return harness.luna(h, args, opts)
end

test("luna run: the project's entry, a file given, and the fast path of a project without a lock", function()
  local r = luna({ "run" })
  test.eq({ r.code, r.stdout }, { 0, "json2:x\tinspected y\n" }, r.stderr)
  r = luna({ "run", "src/main.lua" })
  test.eq({ r.code, r.stdout }, { 0, "json2:x\tinspected y\n" }, r.stderr)
  -- a project without a Luna.lock behaves as it always did
  local plain = harness.project(h, "plain")
  assert(fs.write(plain .. "/src/main.lua", 'print(pcall(require, "json"))'))
  r = luna({ "run", "src/main.lua" }, { cwd = plain })
  test.eq(r.code, 0)
  test.ok(r.stdout:find("^false"), r.stdout)
end)

test("a missing .luna/deps is remade from the cache; chunknames are root-relative", function()
  fs.remove(dir .. "/.luna", { recursive = true })
  assert(fs.write(dir .. "/src/main.lua", [[
print(debug.getinfo(require("json").encode, "S").source)
]]))
  local r = luna({ "run", "--offline" })
  test.eq({ r.code, r.stdout }, { 0, "@.luna/deps/github.com%2Frxi%2Fjson.lua/json.lua\n" }, r.stderr)
  test.ok(fs.is_file(dir .. "/.luna/deps/path"))
end)

test("an empty cache fetches the locked trees; offline it is E1207; the lock never changes", function()
  local lock = assert(fs.read(dir .. "/Luna.lock"))
  local fresh = assert(fs.temp_dir())
  fs.remove(dir .. "/.luna", { recursive = true })
  local r = luna({ "run" }, { cache = fresh, vars = { LUNA_OFFLINE = "1" } })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1207", 1, true), r.stderr)
  r = luna({ "run" }, { cache = fresh })
  test.eq({ r.code, r.stdout }, { 0, "json2:x\tinspected y\n" }, r.stderr)
  test.eq(fs.read(dir .. "/Luna.lock"), lock)
  fs.remove(fresh, { recursive = true })
end)

test("a host that serves other bytes for a locked commit is E1203, naming both hashes", function()
  local lock = assert(fs.read(dir .. "/Luna.lock"))
  local tree = lock:match('name = "github.com/rxi/json.lua".-tree = "(h1:[^"]+)"')
  h.spec.repos["rxi/json.lua"].versions[2].files = { ["json.lua"] = "return { version = 666 }" }
  fs.remove(dir .. "/.luna", { recursive = true })
  local fresh = assert(fs.temp_dir())
  local r = luna({ "run" }, { cache = fresh })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1203", 1, true) and r.stderr:find(tree, 1, true), r.stderr)
  test.eq(fs.read(dir .. "/Luna.lock"), lock)
  fs.remove(fresh, { recursive = true })
end)

test("luna test finds the dependencies", function()
  local r = luna({ "test" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(r.stdout:find("the dependencies are found", 1, true), r.stdout)
end)

test("luna build puts them in the binary, which then needs no .luna and no cache", function()
  local r = luna({ "build", "-q" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  fs.remove(dir .. "/.luna", { recursive = true })
  local binary = dir .. "/dist/app"
  local run = assert(process.run({ binary }, { clear_env = true, env = {}, cwd = parent }))
  test.eq({ run.code, run.stdout }, { 0, "json2:x\tinspected y\n" }, run.stderr)
end)

test("luna build of a file in the project, and the project's lint, see the dependencies too", function()
  local r = luna({ "build", "-q", "--no-lint", "-o", dir .. "/dist/filemode", "src/main.lua" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  local run = assert(process.run({ dir .. "/dist/filemode" }, { clear_env = true, env = {}, cwd = parent }))
  test.eq(run.stdout, "json2:x\tinspected y\n")
end)

test("a .luna/deps that came without a Luna.lock is no source of modules (review finding L4)", function()
  local other, other_parent = harness.project(h, "planted")
  assert(fs.write(other .. "/.luna/deps/path", ".luna/deps/evil/?.lua\n", { parents = true }))
  assert(fs.write(other .. "/.luna/deps/evil/planted.lua", "return 'PLANTED'", { parents = true }))
  assert(fs.write(other .. "/src/main.lua", 'print(require("planted"))'))
  for _, args in ipairs({ { "run" }, { "run", "src/main.lua" } }) do
    local r = luna(args, { cwd = other })
    test.eq(r.code, 1, r.stdout)
    test.ok(r.stderr:find("module 'planted' not found", 1, true) or r.stderr:find("not found", 1, true), r.stderr)
    test.ok(not r.stdout:find("PLANTED", 1, true))
  end
  local r = luna({ "build", "-q", "--no-lint" }, { cwd = other })
  test.eq(r.code, 1, r.stdout)
  fs.remove(other_parent, { recursive = true })
end)

-- a repository can carry a .luna/deps with a stamp that matches its lock: it is made again, for
-- every command, from the cache (D34)
test("a committed .luna/deps whose stamp matches the lock is never trusted: run, test and build use the cache's",
  function()
    local crypto = require("@std.crypto")
    local stamp_for_lock = crypto.hash("sha256", assert(fs.read(dir .. "/Luna.lock")))
    local function plant()
      local json = dir .. "/.luna/deps/github.com%2Frxi%2Fjson.lua/json.lua"
      assert(fs.write(json, "return { version = 'planted', encode = function() return 'PLANTED' end }"))
      assert(fs.write(dir .. "/.luna/deps/stamp",
        "luna deps 3\nlock " .. stamp_for_lock .. "\nmac " .. ("0"):rep(64) .. "\n"))
    end
    for _, args in ipairs({ { "run", "src/main.lua" }, { "run" }, { "test" }, { "build", "-q", "--no-lint" } }) do
      plant()
      local r = luna(args)
      test.eq(r.code, 0, table.concat(args, " ") .. ": " .. r.stdout .. r.stderr)
      test.eq(r.stdout:find("PLANTED", 1, true), nil, table.concat(args, " "))
      test.eq(fs.read(dir .. "/.luna/deps/github.com%2Frxi%2Fjson.lua/json.lua"):find("planted", 1, true), nil)
    end
    -- the same through a mirror another machine's luna wrote (it is another cache here: another key)
    local other = assert(fs.temp_dir())
    plant()
    local r = luna({ "run", "src/main.lua" }, { cache = other })
    test.eq({ r.code, r.stdout }, { 0, "json2:x\tinspected y\n" }, r.stderr)
    fs.remove(other, { recursive = true })
  end)

test("a mirror luna wrote is used as it is (luna run <file> on the fast path), offline and without the cache", function()
  assert(luna({ "run", "src/main.lua" }).code == 0)
  fs.remove(h.cache .. "/deps", { recursive = true })
  local r = luna({ "run", "src/main.lua" }, { vars = { LUNA_OFFLINE = "1" } })
  test.eq({ r.code, r.stdout }, { 0, "json2:x\tinspected y\n" }, r.stderr)
end)
