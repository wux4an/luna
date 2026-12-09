-- A git dependency whose build.lua makes a C module: compiled by luna, linked into what run, test and build make.
package.path = "tests/deps/e2e/?.lua;" .. package.path
local fs = require("@std.fs")
local harness = require("harness")
local process = require("@std.process")
local test = require("@std.test")

local C_SOURCE = [[
#include "lua.h"
#include "lauxlib.h"
#ifndef OFFSET
#define OFFSET 0
#endif
static int add(lua_State *L) {
    lua_pushnumber(L, luaL_checknumber(L, 1) + luaL_checknumber(L, 2) + OFFSET);
    return 1;
}
int luaopen_cmod(lua_State *L) {
    lua_newtable(L);
    lua_pushcfunction(L, add);
    lua_setfield(L, -2, "add");
    return 1;
}
]]
local BUILD = table.concat({
  'local build = require("@std.build")\n',
  'build.native("cmod", build.cc({ sources = { "c/cmod.c" }, defines = { "OFFSET=10" } }))\n',
}, "")
local FILES = {
  ["Luna.toml"] = '[package]\nname = "cmod"\nversion = "0.1.0"\n',
  ["build.lua"] = BUILD,
  ["c/cmod.c"] = C_SOURCE,
  ["src/cmod/helper.lua"] = "return 'helper'",
}

local h, dir, parent
test.before_each(function()
  local spec = harness.spec()
  spec.repos["ana/cmod"] = { versions = { { tag = "v1.0.0", files = FILES } } }
  h = harness.start(spec)
  dir, parent = harness.project(h)
  assert(fs.write(dir .. "/src/main.lua", 'local cmod = require("cmod")\nprint(cmod.add(1, 2), require("cmod.helper"))\n'))
  assert(fs.write(dir .. "/tests/cmod_test.lua",
    'local test = require("@std.test")\ntest("c module", function() test.eq(require("cmod").add(2, 3), 15) end)\n'))
end)
test.after_each(function()
  h.stop()
  fs.remove(parent, { recursive = true })
end)

local function luna(args, opts)
  opts = opts or {}
  opts.cwd = dir
  return harness.luna(h, args, opts)
end

test("add: the package lists its Lua modules; its build.lua's C module is not in the lock", function()
  local r = luna({ "add", "github.com/ana/cmod" })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "+ github.com/ana/cmod v1.0.0 (cmod.helper)\n")
  local lock = fs.read(dir .. "/Luna.lock")
  test.ok(lock:find('modules = ["cmod.helper"]\n', 1, true), lock)
  test.ok(not lock:find("native", 1, true), lock)
  test.eq(fs.read(dir .. "/.luna/deps/github.com%2Fana%2Fcmod/cmod/helper.lua"), "return 'helper'")
end)

test("run, run <file>, test, build: the module is compiled with its defines and linked", function()
  assert(luna({ "add", "github.com/ana/cmod" }).code == 0)
  local r = luna({ "run" })
  test.eq({ r.code, r.stdout }, { 0, "13\thelper\n" }, r.stderr)
  -- a file never runs build.lua: the dependency's C module is not there for it
  r = luna({ "run", "src/main.lua" })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("module 'cmod' not found", 1, true), r.stderr)
  r = luna({ "test" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(r.stdout:find("c module", 1, true), r.stdout)
  r = luna({ "build", "-q" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  fs.remove(dir .. "/.luna", { recursive = true })
  local run = assert(process.run({ dir .. "/dist/app" }, { clear_env = true, env = {}, cwd = parent }))
  test.eq({ run.code, run.stdout }, { 0, "13\thelper\n" }, run.stderr)
end)

-- (the other targets' bundles are installed only where `xmake bundle <arch>` ran)
local prefix = require("@std.env").executable():match("^(.*)/[^/]*$")
local cross = fs.is_dir(prefix .. "/lib/luna/targets/aarch64-unknown-linux-musl")
  and fs.is_dir(prefix .. "/lib/luna/targets/riscv64-unknown-linux-musl")
local cross_test = cross and test or test.skip
cross_test("build for other targets compiles the module for each (not run here: no qemu in this suite)", function()
  assert(luna({ "add", "github.com/ana/cmod" }).code == 0)
  local r = luna({ "build", "-q", "-t", "linux/arm64", "-t", "linux/rv64" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(fs.is_file(dir .. "/dist/app-linux-arm64") and fs.is_file(dir .. "/dist/app-linux-rv64"))
end)

test("a program that does not require the module links nothing of it", function()
  assert(luna({ "add", "github.com/ana/cmod" }).code == 0)
  assert(fs.write(dir .. "/src/main.lua", 'print("no c here")'))
  local r = luna({ "build", "-q" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  local without = #fs.read(dir .. "/dist/app" .. (require("@std.env").os == "windows" and ".exe" or ""))
  assert(fs.write(dir .. "/src/main.lua", 'print(require("cmod").add(1, 2))'))
  r = luna({ "build", "-q" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(#fs.read(dir .. "/dist/app" .. (require("@std.env").os == "windows" and ".exe" or "")) > without, "required: the module is linked")
end)

test("a C compile error is reported when the program is built, with the build script's file", function()
  h.spec.repos["ana/cmod"].versions[1].files["c/cmod.c"] = "this is not C"
  assert(luna({ "add", "github.com/ana/cmod" }).code == 0)
  local r = luna({ "run" })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("cmod.c", 1, true), r.stderr)
end)
