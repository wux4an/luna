-- The third adversarial pass over build.lua, the part about directories
-- (internals/specs/build-script.md, decisions 41 and 44): what build.install
-- writes through, and the programs of luna test. They write only in
-- directories they make.
local fs = require("@std.fs")
local test = require("@std.test")
local helpers = require("helpers")
local internal = require("luna.internal")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

local outsides = {}
test.after_all(function()
  for _, dir in ipairs(outsides) do fs.remove(dir, { recursive = true }) end
end)

local function outside(files)
  local dir = assert(fs.realpath(assert(fs.temp_dir({ prefix = "luna-outside-" }))))
  outsides[#outsides + 1] = dir
  for path, text in pairs(files or {}) do
    assert(fs.mkdir(dir .. "/" .. (path:match("^(.*)/[^/]*$") or "."), { parents = true }))
    assert(fs.write(dir .. "/" .. path, text))
  end
  return dir
end

local HEAD = 'local build = require("@std.build")\nlocal fs = require("@std.fs")\n'

-- 8: build.install writes where it should -------------------------------------------------------------------------

test("8: install over a link at the destination replaces the link, and a planted temporary name is not used", function()
  local out = outside({ ["victim.txt"] = "keep" })
  local dir = project({
    ["Luna.toml"] = '[package]\nname = "x"\nversion = "0.1.0"\n[build]\nentry = false\n',
    ["build.lua"] = HEAD .. 'assert(fs.write(build.out .. "/t.txt", "installed"))\n'
      .. 'build.install(build.out .. "/t.txt", "bin/tool")\n',
    ["dist/bin/.keep"] = "",
  })
  assert(fs.symlink(out .. "/victim.txt", dir .. "/dist/bin/tool"))
  -- Names the temporary of the old scheme could have had.
  local pid = internal.pid()
  for n = pid - 20, pid + 400 do
    fs.symlink(out .. "/victim.txt", ("%s/dist/bin/tool.luna-%d"):format(dir, n))
  end
  local r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.eq(fs.read(out .. "/victim.txt"), "keep")
  test.eq(fs.read(dir .. "/dist/bin/tool"), "installed")
  test.eq(fs.lstat(dir .. "/dist/bin/tool").type, "file")
end)

test("9: the programs of luna test live in a directory that is pruned by age, not by a pid", function()
  local cache = assert(helpers.CACHE)
  local base = cache .. "/test"
  assert(fs.mkdir(base, { parents = true }))
  -- A run of another process namespace: its pid is not in /proc here.
  local young, old, legacy = base .. "/bin-999999991-aa", base .. "/bin-999999992-bb", base .. "/bin-999999993"
  for _, dir in ipairs({ young, old, legacy }) do assert(fs.write(dir .. "/1", "x", { parents = true })) end
  assert(fs.touch(old, { mtime = os.time() - 3 * 86400 }))
  assert(fs.touch(legacy, { mtime = os.time() - 3 * 86400 }))
  local files = {
    ["Luna.toml"] = helpers.MINIMAL,
    ["src/main.lua"] = "print(1)\n",
    ["build.lua"] = HEAD .. 'build.native("fast", build.cc({ sources = { "c/f.c" } }))\n',
    ["c/f.c"] = '#include "lua.h"\nint luaopen_fast(lua_State *L) { lua_pushnumber(L, 41); return 1; }\n',
    ["tests/fast_test.lua"] =
    'local test = require("@std.test")\ntest("n", function() test.eq(require("fast"), 41) end)\n',
  }
  local dir = project(files)
  local r = luna({ "test" }, dir)
  local young_kept, old_gone, legacy_gone = fs.exists(young), not fs.exists(old), not fs.exists(legacy)
  fs.remove(young, { recursive = true })
  fs.remove(old, { recursive = true })
  fs.remove(legacy, { recursive = true })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(young_kept, "a young directory of another run was removed")
  test.ok(old_gone and legacy_gone, "an old directory stayed")
end)

test("9: luna test installs nothing in the directory of its programs", function()
  local files = {
    ["Luna.toml"] = helpers.MINIMAL,
    ["src/main.lua"] = "print(1)\n",
    ["build.lua"] = HEAD .. 'build.native("fast", build.cc({ sources = { "c/f.c" } }))\n'
      .. 'assert(fs.write(build.out .. "/1", "INSTALLED"))\nbuild.install(build.out .. "/1", "1")\n',
    ["c/f.c"] = '#include "lua.h"\nint luaopen_fast(lua_State *L) { lua_pushnumber(L, 41); return 1; }\n',
    ["tests/fast_test.lua"] =
    'local test = require("@std.test")\ntest("n", function() test.eq(require("fast"), 41) end)\n',
  }
  local dir = project(files)
  local r = luna({ "test" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(not fs.exists(dir .. "/dist/1"), "luna test installs")
  local listing = {}
  for entry in fs.walk(helpers.CACHE .. "/test") do listing[#listing + 1] = entry.path end
  for _, path in ipairs(listing) do
    if path:find("/bin%-") and fs.is_file(path) then test.ok(fs.read(path) ~= "INSTALLED", path) end
  end
end)
