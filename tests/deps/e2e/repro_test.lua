-- The same Luna.toml and Luna.lock give the same binary bytes: from another path, with an empty cache,
-- with git libraries and one whose build.lua makes a C module.
package.path = "tests/deps/e2e/?.lua;" .. package.path
local fs = require("@std.fs")
local harness = require("harness")
local test = require("@std.test")

local C_SOURCE = [[
#include "lua.h"
#include "lauxlib.h"
static int twice(lua_State *L) { lua_pushnumber(L, 2 * luaL_checknumber(L, 1)); return 1; }
int luaopen_cmod(lua_State *L) { lua_newtable(L); lua_pushcfunction(L, twice); lua_setfield(L, -2, "twice"); return 1; }
]]
local BUILD = 'local build = require("@std.build")\nbuild.native("cmod", build.cc({ sources = { "c/cmod.c" } }))\n'

test("two checkouts of one lock, in other directories and with empty caches, build the same bytes", function()
  local spec = harness.spec()
  spec.repos["ana/cmod"] = {
    versions = { {
      tag = "v1.0.0",
      files = {
        ["Luna.toml"] = '[package]\nname = "cmod"\nversion = "0.1.0"\n',
        ["build.lua"] = BUILD,
        ["c/cmod.c"] = C_SOURCE,
        ["src/cmod/extra.lua"] = "return 1",
      },
    } },
  }
  local h = harness.start(spec)
  local dir, parent = harness.project(h)
  assert(fs.write(dir .. "/src/main.lua",
    'print(require("json").encode("x"), require("inspect")("y"), require("cmod").twice(4))\n'))
  local r = harness.luna(h, { "add", "github.com/rxi/json.lua", "github.com/kikito/inspect.lua", "github.com/ana/cmod" },
    { cwd = dir })
  assert(r.code == 0, r.stderr)
  -- a second checkout: the sources and the lock, nothing of .luna or dist
  local other_parent = assert(fs.temp_dir())
  local other = other_parent .. "/a/b/checkout"
  assert(fs.mkdir(other, { parents = true }))
  for _, name in ipairs({ "Luna.toml", "Luna.lock" }) do
    assert(fs.write(other .. "/" .. name,
      assert(fs.read(dir .. "/" .. name))))
  end
  assert(fs.copy(dir .. "/src", other .. "/src", { recursive = true }))
  local first = harness.luna(h, { "build", "-q", "--no-lint" }, { cwd = dir })
  test.eq(first.code, 0, first.stdout .. first.stderr)
  local fresh = assert(fs.temp_dir())
  local second = harness.luna(h, { "build", "-q", "--no-lint" }, { cwd = other, cache = fresh })
  test.eq(second.code, 0, second.stdout .. second.stderr)
  local a, b = assert(fs.read(dir .. "/dist/app" .. (require("@std.env").os == "windows" and ".exe" or ""))), assert(fs.read(other .. "/dist/app" .. (require("@std.env").os == "windows" and ".exe" or "")))
  test.ok(#a > 100000)
  test.eq(#a, #b)
  test.ok(a == b, "the binaries differ")
  fs.remove(parent, { recursive = true })
  fs.remove(other_parent, { recursive = true })
  fs.remove(fresh, { recursive = true })
  h.stop()
end)
