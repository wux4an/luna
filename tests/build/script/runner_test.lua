-- build.lua, the runner (internals/specs/build-script.md): when it runs,
-- what it knows, how it fails. The real binary, an empty environment.
local fs = require("@std.fs")
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

local INFO = [[
local build = require("@std.build")
print(("target=%s host=%s mode=%s root=%s"):format(build.target.os .. "/" .. build.target.arch,
  build.host.os .. "/" .. build.host.arch, build.mode, build.root))
print("package=" .. build.package.name .. " " .. build.package.version .. " jobs=" .. (build.jobs >= 1 and "ok" or "bad"))
print("out=" .. build.out:match("[^/]*$"))
]]

local MAIN = 'print("main")\n'

test("luna run runs build.lua first, for the host in debug, then the entry", function()
  local dir = project({ ["build.lua"] = INFO, ["src/main.lua"] = MAIN })
  local r = luna({ "run" }, dir)
  test.eq(r.code, 0, r.stderr)
  local arch = r.stdout:match("target=linux/([%w_]+) ")
  test.ok(arch, r.stdout)
  test.eq(r.stdout, ("target=linux/%s host=linux/%s mode=debug root=%s\npackage=x 0.1.0 jobs=ok\nout=work\nmain\n")
    :format(arch, arch, dir))
end)

test("luna run <file> never runs it", function()
  local dir = project({ ["build.lua"] = 'print("ran")', ["src/main.lua"] = MAIN, ["other.lua"] = 'print("other")' })
  local r = luna({ "run", "other.lua" }, dir)
  test.eq(r.stdout, "other\n")
  r = luna({ "run", "src/main.lua" }, dir)
  test.eq(r.stdout, "main\n")
end)

test("luna test runs it once, before the tests", function()
  local dir = project({
    ["build.lua"] = 'print("ran")',
    ["src/main.lua"] = MAIN,
    ["tests/a_test.lua"] = 'local test = require("@std.test")\ntest("a", function() test.ok(true) end)\n',
    ["tests/b_test.lua"] = 'local test = require("@std.test")\ntest("b", function() test.ok(true) end)\n',
  })
  local r = luna({ "test" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(r.stdout:find("^ran\n"), r.stdout)
  test.eq(select(2, r.stdout:gsub("ran\n", "")), 1)
end)

test("a project without build.lua runs as before; script = false turns it off", function()
  local dir = project({ ["src/main.lua"] = MAIN })
  test.eq(luna({ "run" }, dir).stdout, "main\n")
  dir = project({
    ["Luna.toml"] = helpers.MINIMAL .. "[build]\nscript = false\n",
    ["build.lua"] = 'error("must not run")',
    ["src/main.lua"] = MAIN,
  })
  local r = luna({ "run" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "main\n")
end)

test("[build] script names another file; a missing one is E1105", function()
  local dir = project({
    ["Luna.toml"] = helpers.MINIMAL .. '[build]\nscript = "tools/gen.lua"\n',
    ["tools/gen.lua"] = 'print("gen")',
    ["src/main.lua"] = MAIN,
  })
  test.eq(luna({ "run" }, dir).stdout, "gen\nmain\n")
  assert(fs.remove(dir .. "/tools/gen.lua"))
  local r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1105", 1, true) and r.stderr:find("tools/gen.lua", 1, true), r.stderr)
end)

test("a failure stops the command with the script's message and line (E1101)", function()
  local dir = project({
    ["build.lua"] = 'local build = require("@std.build")\n\nbuild.fail("no data")\n',
    ["src/main.lua"] = MAIN,
  })
  local r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.eq(r.stdout, "")
  test.ok(r.stderr:find("E1101", 1, true), r.stderr)
  test.ok(r.stderr:find("error[E1101]: no data", 1, true) and r.stderr:find("--> build.lua:3", 1, true), r.stderr)
  dir = project({ ["build.lua"] = "local x = nil\nx.y = 1\n", ["src/main.lua"] = MAIN })
  r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("--> build.lua:2", 1, true), r.stderr)
end)

test("a script cannot end the process (os.exit is not offered)", function()
  local dir = project({ ["build.lua"] = "os.exit(3)", ["src/main.lua"] = MAIN })
  local r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1103", 1, true) and r.stderr:find("os.exit", 1, true), r.stderr)
end)

test("build.warn goes on, with the script's line", function()
  local dir = project({
    ["build.lua"] = 'local build = require("@std.build")\nbuild.warn("careful")\n',
    ["src/main.lua"] = MAIN,
  })
  local r = luna({ "run" }, dir)
  test.eq(r.code, 0)
  test.eq(r.stdout, "main\n")
  test.ok(r.stderr:find("W1101", 1, true) and r.stderr:find("careful", 1, true), r.stderr)
  test.ok(r.stderr:find("--> build.lua:2", 1, true), r.stderr)
end)

test("luna build runs it for the target, with the mode asked", function()
  local dir = project({
    ["build.lua"] = 'local build = require("@std.build")\nprint("mode=" .. build.mode)\n',
    ["src/main.lua"] = MAIN,
  })
  local r = luna({ "build", "-O", "size", "-q" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "mode=size\n")
  test.eq(assert(require("@std.process").run({ dir .. "/dist/x" })).stdout, "main\n")
end)

test("@std.build exists only in build.lua", function()
  local dir = project({ ["src/main.lua"] = 'require("@std.build")\n' })
  local r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("@std.build exists only in build.lua", 1, true), r.stderr)
end)
