-- C from build.lua (internals/specs/build-script.md): build.cc, archive,
-- native and executable, with luna's own compiler.
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

local FAST_C = [[
#include <lua.h>
#include <lauxlib.h>
#include "value.h"
static const char *marker = "unique-marker-of-fast";
static int answer(lua_State *L) {
  lua_pushinteger(L, VALUE);
  lua_pushstring(L, marker);
  return 2;
}
int luaopen_fast(lua_State *L) {
  lua_newtable(L);
  lua_pushcfunction(L, answer);
  lua_setfield(L, -2, "answer");
  return 1;
}
]]

local BUILD = [[
local build = require("@std.build")
local objects = build.cc({ sources = { "c/fast.c" }, includes = { "c" }, defines = { "EXTRA=1" } })
build.native("fast", objects)
]]

local function files(extra)
  local all = {
    ["build.lua"] = BUILD,
    ["c/fast.c"] = FAST_C,
    ["c/value.h"] = "#define VALUE 41\n",
    ["src/main.lua"] = 'local n, m = require("fast").answer()\nprint(n, m)\n',
  }
  for path, text in pairs(extra or {}) do all[path] = text end
  return all
end

test("a native module from build.cc: luna build links it, and luna run loads it", function()
  local dir = project(files())
  local r = luna({ "build", "-q", "-O", "debug" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(assert(process.run({ dir .. "/dist/x" }, { clear_env = true })).stdout, "41\tunique-marker-of-fast\n")
  r = luna({ "run" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "41\tunique-marker-of-fast\n")
  r = luna({ "run", "--", "a" }, dir)
  test.eq(r.stdout, "41\tunique-marker-of-fast\n")
end)

test("the native module is linked only when the program requires it", function()
  local dir = project(files({ ["src/main.lua"] = "print('hello')\n" }))
  local r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(not assert(fs.read(dir .. "/dist/x")):find("unique-marker-of-fast", 1, true))
  assert(fs.write(dir .. "/src/main.lua", 'print(require("fast").answer())\n'))
  r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(assert(fs.read(dir .. "/dist/x")):find("unique-marker-of-fast", 1, true))
end)

test("a header the source includes is an input: changing it reruns the script and recompiles", function()
  local dir = project(files())
  test.eq(luna({ "run" }, dir).stdout, "41\tunique-marker-of-fast\n")
  assert(fs.write(dir .. "/c/value.h", "#define VALUE 42\n"))
  test.eq(luna({ "run" }, dir).stdout, "42\tunique-marker-of-fast\n")
end)

test("objects are cached by content: a rerun of the script compiles nothing again", function()
  local dir = project(files())
  test.eq(luna({ "run" }, dir).code, 0)
  local function objects()
    local found = {}
    for _, name in ipairs(fs.list(helpers.CACHE .. "/build-cc") or {}) do found[name] = true end
    return found
  end
  local before = objects()
  assert(fs.write(dir .. "/build.lua", BUILD .. "-- another comment\n"))
  test.eq(luna({ "run" }, dir).code, 0)
  test.eq(objects(), before)
end)

test("a compile error stops the build with luna's diagnostics and E1106", function()
  local dir = project(files({ ["c/fast.c"] = "int x = ;\n" }))
  local r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("c/fast.c:1", 1, true), r.stderr)
  test.ok(r.stderr:find("E1106", 1, true), r.stderr)
end)

test("a native module name used twice is E1107", function()
  local dir = project(files({ ["build.lua"] = BUILD .. 'build.native("fast", {})\n' }))
  local r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1107", 1, true), r.stderr)
end)

test("build.archive and build.executable make files in build.out", function()
  local dir = project(files({
    ["build.lua"] = [[
local build = require("@std.build")
local fs = require("@std.fs")
local objects = build.cc({ sources = { "c/tool.c" }, host = true })
local archive = build.archive("tool", objects)
local exe = build.executable({ name = "tool", objects = { archive }, host = true })
build.module("report", ("return %q"):format(tostring(fs.is_file(archive)) .. tostring(fs.is_file(exe))))
]],
    ["c/tool.c"] = "int main(void) { return 0; }\n",
    ["src/main.lua"] = 'print(require("report"))\n',
  }))
  local r = luna({ "run" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "truetrue\n")
end)

test("luna test: a project with a native module says why it cannot load it (E1108)", function()
  local dir = project(files({
    ["tests/a_test.lua"] = 'local test = require("@std.test")\ntest("n", function() require("fast") end)\n',
  }))
  local r = luna({ "test" }, dir)
  test.eq(r.code, 1)
  test.ok((r.stdout .. r.stderr):find("E1108", 1, true), r.stdout .. r.stderr)
end)
