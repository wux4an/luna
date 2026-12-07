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
  -- (a cache of its own: the tests that run beside this one compile the same sources into the shared one)
  local cache = assert(fs.temp_dir({ prefix = "luna-cc-cache-" }))
  local vars = { LUNA_CACHE_DIR = cache }
  local dir = project(files())
  test.eq(luna({ "run" }, dir, vars).code, 0)
  local function objects()
    local found = {}
    for _, name in ipairs(fs.list(cache .. "/build-cc") or {}) do found[name] = true end
    return found
  end
  local before = objects()
  assert(fs.write(dir .. "/build.lua", BUILD .. "-- another comment\n"))
  test.eq(luna({ "run" }, dir, vars).code, 0)
  test.eq(objects(), before)
  fs.remove(cache, { recursive = true })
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

-- `luna test` of a project with native modules (internals/specs/build-script.md,
-- decision 18): a test file that requires one runs as a host debug program.
local NATIVE_TESTS = {
  ["src/wrap.lua"] = 'return { value = function() return (require("fast").answer()) end }\n',
  ["tests/fast_test.lua"] = [[
local test = require("@std.test")
test("native answer", function() test.eq(require("fast").answer(), 41) end)
test("through src", function() test.eq(require("wrap").value(), 41) end)
test("a failing one", function() test.eq(require("fast").answer(), 0) end)
test.skip("skipped one", function() end)
test("other name", function() end)
]],
  ["tests/plain_test.lua"] = 'local test = require("@std.test")\ntest("plain", function() test.eq(1, 1) end)\n',
}

test("luna test: a file that requires a native module runs, with the report, the chunkname and the order", function()
  local dir = project(files(NATIVE_TESTS))
  local r = luna({ "test" }, dir)
  local out = r.stdout .. r.stderr
  test.eq(r.code, 1, out)
  test.ok(not out:find("E1108", 1, true), out)
  test.ok(out:find("✓ native answer", 1, true) and out:find("✓ through src", 1, true), out)
  test.ok(out:find("✗ a failing one", 1, true), out)
  test.ok(out:find("tests/fast_test.lua:4:", 1, true), out)
  test.ok(out:find("✓ plain", 1, true), out)
  test.ok(out:find("tests/fast_test.lua", 1, true) < out:find("tests/plain_test.lua", 1, true), out)
  test.ok(out:find("5 test(s) in 2 file(s): 4 passed, 1 failed, 1 skipped", 1, true), out)
  test.ok(out:find("failures:", 1, true) and out:find("fast_test.lua › a failing one", 1, true), out)
end)

test("luna test: --filter, -j 2 and a file that calls test.only", function()
  local dir = project(files(NATIVE_TESTS))
  local r = luna({ "test", "--filter", "native", "-j", "2" }, dir)
  local out = r.stdout .. r.stderr
  test.eq(r.code, 0, out)
  test.ok(out:find("1 test(s) in 2 file(s): 1 passed, 0 failed", 1, true), out)
  assert(fs.write(dir .. "/tests/only_test.lua", 'local test = require("@std.test")\n'
    .. 'test.only("the one", function() test.eq(require("fast").answer(), 41) end)\n'
    .. 'test("not run", function() error("ran") end)\n'))
  r = luna({ "test", "tests/only_test.lua" }, dir)
  out = r.stdout .. r.stderr
  test.eq(r.code, 0, out)
  test.ok(out:find("✓ the one", 1, true) and not out:find("✗", 1, true), out)
end)

test("luna test: a timeout kills the program, and a crash is reported", function()
  local dir = project(files({
    ["tests/slow_test.lua"] = 'local test = require("@std.test")\nrequire("fast")\ntest("loops", function() '
      .. "while true do end end)\n",
    ["tests/crash_test.lua"] = 'require("fast")\nos.exit(3)\n',
  }))
  local r = luna({ "test", "--timeout", "1" }, dir)
  local out = r.stdout .. r.stderr
  test.eq(r.code, 1, out)
  test.ok(out:find("E0803", 1, true), out)
  test.ok(out:find("E0804", 1, true), out)
end)

test("luna test: snapshots of a native test, and --update-snapshots", function()
  local dir = project(files({
    ["tests/snap_test.lua"] = 'local test = require("@std.test")\n'
      .. 'test("snap", function() test.snapshot("answer " .. require("fast").answer()) end)\n',
  }))
  local r = luna({ "test", "--update-snapshots" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  r = luna({ "test" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  assert(fs.write(dir .. "/c/value.h", "#define VALUE 42\n"))
  r = luna({ "test" }, dir)
  test.eq(r.code, 1, r.stdout .. r.stderr)
  test.ok((r.stdout .. r.stderr):find("differs", 1, true), r.stdout .. r.stderr)
  r = luna({ "test", "--update-snapshots" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
end)

test("luna test: --bench and doctests keep E1108 for a native module", function()
  local dir = project(files({
    ["bench/x_bench.lua"] = 'local bench = require("@std.bench")\nbench("n", function() require("fast") end)\n',
  }))
  local r = luna({ "test", "--bench" }, dir)
  test.eq(r.code, 1)
  test.ok((r.stdout .. r.stderr):find("E1108", 1, true), r.stdout .. r.stderr)
end)
