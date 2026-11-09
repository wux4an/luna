-- @std.build exists only in build.lua (internals/specs/build-script.md,
-- decisions 5 and 6): at run time, in luna build and in luna lint.
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

local USES = 'local build = require("@std.build")\nprint(build.mode)\n'

test("luna run of a file that requires it raises, naming build.lua", function()
  local dir = project({ ["src/main.lua"] = USES })
  local r = luna({ "run", "src/main.lua" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("@std.build exists only in build.lua", 1, true), r.stderr)
  r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("@std.build exists only in build.lua", 1, true), r.stderr)
end)

test("a module the script requires cannot require it either", function()
  local dir = project({
    ["build.lua"] = 'require("helper")\n',
    ["helper.lua"] = USES,
    ["src/main.lua"] = "print(1)\n",
  })
  local r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("@std.build exists only in build.lua", 1, true), r.stderr)
end)

test("luna test: a test file that requires it raises", function()
  local dir = project({
    ["tests/a_test.lua"] = 'local test = require("@std.test")\ntest("x", function() require("@std.build") end)\n',
    ["src/main.lua"] = "print(1)\n",
  })
  local r = luna({ "test" }, dir)
  test.eq(r.code, 1)
  test.ok((r.stdout .. r.stderr):find("@std.build exists only in build.lua", 1, true), r.stdout .. r.stderr)
end)

test("luna build refuses a program that requires it (E1111), named by its file and line", function()
  local dir = project({ ["src/main.lua"] = 'print(1)\nlocal build = require("@std.build")\n' })
  local r = luna({ "build", "-q", "--no-lint" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1111", 1, true) and r.stderr:find("src/main.lua:2", 1, true), r.stderr)
  r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 1, "the lint refuses it too")
end)

test("luna lint reports it outside the build script and nowhere in it", function()
  local dir = project({
    ["build.lua"] = USES,
    ["src/main.lua"] = USES,
  })
  local r = luna({ "lint", "--format", "short", "src/main.lua" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stdout:find("L1050", 1, true) and r.stdout:find("src/main.lua:1", 1, true), r.stdout .. r.stderr)
  r = luna({ "lint", "--format", "short", "build.lua" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(not r.stdout:find("L1050", 1, true), r.stdout)
end)
