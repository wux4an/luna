-- What build.lua generates (internals/specs/build-script.md): Lua modules and
-- files that `luna run`, `luna test` and a built binary all see the same.
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

local BUILD = [[
local build = require("@std.build")
build.module("version", 'return { text = "1.2", chunk = debug.getinfo(1, "S").source }')
build.module("tools.names", 'return { "a", "b" }')
build.file("banner.txt", "built by luna\n")
build.file("data/table.txt", "one\n")
build.file("data/other.txt", "two\n")
]]

local MAIN = [[
local embed = require("@std.embed")
local version = require("version")
print(version.text, version.chunk)
print(#require("tools.names"))
print(embed.file("@build/banner.txt"):gsub("\n", ""))
local files = embed.files("@build/data/*.txt")
print(table.concat(files:paths(), ","), files:read("data/table.txt"):gsub("\n", ""))
]]

test("luna run: the generated modules and files, as @build/", function()
  local dir = project({ ["build.lua"] = BUILD, ["src/main.lua"] = MAIN })
  local r = luna({ "run" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "1.2\t@build/version.lua\n2\nbuilt by luna\t1\ndata/other.txt,data/table.txt\tone\t1\n")
end)

test("luna test: the same, in each file's process", function()
  local dir = project({
    ["build.lua"] = BUILD,
    ["src/main.lua"] = "return {}\n",
    ["tests/a_test.lua"] = [[
local test = require("@std.test")
local embed = require("@std.embed")
test("generated", function()
  test.eq(require("version").text, "1.2")
  test.eq(require("version").chunk, "@build/version.lua")
  test.eq(require("tools.names"), { "a", "b" })
  test.eq(embed.file("@build/banner.txt"), "built by luna\n")
end)
]],
  })
  local r = luna({ "test" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
end)

test("luna build: a binary that prints what luna run prints", function()
  local dir = project({ ["build.lua"] = BUILD, ["src/main.lua"] = MAIN })
  local r = luna({ "build", "-q", "-O", "debug" }, dir)
  test.eq(r.code, 0, r.stderr)
  local ran = luna({ "run" }, dir).stdout
  local binary = assert(process.run({ dir .. "/dist/x" }, { clear_env = true }))
  test.eq(binary.stdout, ran)
  test.eq(binary.stdout, "1.2\t@build/version.lua\n2\nbuilt by luna\t1\ndata/other.txt,data/table.txt\tone\t1\n")
end)

test("a generated module that a source module has the name of is E1104", function()
  local dir = project({
    ["build.lua"] = 'require("@std.build").module("version", "return 1")',
    ["src/main.lua"] = "print(1)",
    ["src/version.lua"] = "return 2",
  })
  for _, args in ipairs({ { "run" }, { "build", "-q" }, { "test" } }) do
    local r = luna(args, dir)
    test.eq(r.code, 1, args[1])
    test.ok(r.stderr:find("E1104", 1, true) and r.stderr:find("version", 1, true), r.stderr)
  end
end)

test("bad names and paths raise in the script, with its line (E1101)", function()
  local cases = {
    { 'build.module("luna.x", "")', "luna" },
    { 'build.module("a..b", "")', "dotted identifiers" },
    { 'build.module("a-b", "")', "dotted identifiers" },
    { 'build.module("m", 1)', "string" },
    { 'build.module("m", "")\nbuild.module("m", "")', "twice" },
    { 'build.file("../x", "")', ".." },
    { 'build.file("/x", "")', "relative" },
    { 'build.file("x", 1)', "string" },
  }
  for _, case in ipairs(cases) do
    local dir = project({ ["build.lua"] = 'local build = require("@std.build")\n' .. case[1], ["src/main.lua"] = "" })
    local r = luna({ "run" }, dir)
    test.eq(r.code, 1, case[1])
    test.ok(r.stderr:find("E1101", 1, true) and r.stderr:find(case[2], 1, true), case[1] .. "\n" .. r.stderr)
  end
end)

test("a rerun leaves no module or file of an earlier run", function()
  local dir = project({ ["build.lua"] = BUILD, ["src/main.lua"] = "print(1)" })
  test.eq(luna({ "run" }, dir).code, 0)
  assert(fs.write(dir .. "/build.lua", 'require("@std.build").module("only", "return 1")'))
  test.eq(luna({ "run" }, dir).code, 0)
  test.eq(fs.list(dir .. "/.luna/build/modules"), { "only.lua" })
  test.ok(not fs.exists(dir .. "/.luna/build/files/banner.txt"))
end)

test(".luna/build/ holds the last run's modules and files, for the editor", function()
  local dir = project({ ["build.lua"] = BUILD, ["src/main.lua"] = "print(1)" })
  test.eq(luna({ "run" }, dir).code, 0)
  test.eq(fs.read(dir .. "/.luna/build/modules/version.lua"),
    'return { text = "1.2", chunk = debug.getinfo(1, "S").source }')
  test.eq(fs.read(dir .. "/.luna/build/modules/tools/names.lua"), 'return { "a", "b" }')
  test.eq(fs.read(dir .. "/.luna/build/files/data/table.txt"), "one\n")
end)

test("luna lint knows a generated module (types, no module not found)", function()
  local dir = project({
    ["build.lua"] = 'require("@std.build").module("version", "---@class Version\\nlocal version = {}\\nreturn version")',
    ["src/main.lua"] = 'local version = require("version")\nversion.nothing()\n',
  })
  test.eq(luna({ "run" }, dir).code, 1) -- version.nothing is nil
  local r = luna({ "lint" }, dir)
  test.ok(r.stdout:find("Undefined field", 1, true) or r.stderr:find("Undefined field", 1, true), r.stdout .. r.stderr)
end)

test("luna init ignores .luna/", function()
  local dir = assert(fs.temp_dir({ prefix = "luna-init-" }))
  local r = luna({ "init", dir .. "/app" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(fs.read(dir .. "/app/.gitignore"):find(".luna/", 1, true))
end)
