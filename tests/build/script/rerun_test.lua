-- When build.lua runs again (internals/specs/build-script.md): only when what
-- it read, luna, the target, the mode or [build] changed.
local fs = require("@std.fs")
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

-- Runs the project's entry; the script prints "ran" when it runs.
local function ran(dir, vars, args)
  local r = luna(args or { "run" }, dir, vars)
  test.eq(r.code, 0, r.stderr)
  return r.stdout:find("^ran\n") ~= nil
end

local function write(dir, path, text)
  assert(fs.write(dir .. "/" .. path, text, { parents = true }))
end

local function case(script, files)
  files = files or {}
  files["build.lua"] = 'print("ran")\nlocal build = require("@std.build")\nlocal fs = require("@std.fs")\n' .. script
  files["src/main.lua"] = files["src/main.lua"] or "print(1)\n"
  return project(files)
end

test("a second command reuses the results", function()
  local dir = case("build.module(\"a\", \"return 1\")")
  test.ok(ran(dir))
  test.ok(not ran(dir))
  test.ok(not ran(dir, nil, { "test" }))
  -- the generated module is still there for the program
  write(dir, "src/main.lua", 'print(require("a"))\n')
  test.eq(luna({ "run" }, dir).stdout, "1\n")
end)

test("build.lua itself is an input", function()
  local dir = case("")
  test.ok(ran(dir))
  write(dir, "build.lua", assert(fs.read(dir .. "/build.lua")) .. "\n")
  test.ok(ran(dir))
  test.ok(not ran(dir))
end)

test("a file it read: its content, not its time", function()
  local dir = case('assert(fs.read("data.txt"))', { ["data.txt"] = "one" })
  test.ok(ran(dir))
  write(dir, "data.txt", "one") -- new time, same content
  test.ok(not ran(dir))
  write(dir, "data.txt", "two")
  test.ok(ran(dir))
  assert(fs.remove(dir .. "/data.txt"))
  test.eq(luna({ "run" }, dir).code, 1) -- the script fails now
  write(dir, "data.txt", "two")
  test.ok(ran(dir)) -- a failed run is never reused
end)

test("a file it looked for and did not find: creating it reruns", function()
  local dir = case('if fs.exists("optional.txt") then print("has") end')
  test.ok(ran(dir))
  test.ok(not ran(dir))
  write(dir, "optional.txt", "")
  test.ok(ran(dir))
end)

test("a glob's listing, not the content of what it lists", function()
  local dir = case('assert(#fs.glob("data/*.txt") >= 1)', { ["data/a.txt"] = "a" })
  test.ok(ran(dir))
  write(dir, "data/a.txt", "changed")
  test.ok(not ran(dir))
  write(dir, "data/b.txt", "b")
  test.ok(ran(dir))
  test.ok(not ran(dir))
  assert(fs.remove(dir .. "/data/b.txt"))
  test.ok(ran(dir))
end)

test("a directory's listing (fs.list)", function()
  local dir = case('assert(#fs.list("data") >= 1)', { ["data/a.txt"] = "a" })
  test.ok(ran(dir))
  write(dir, "data/a.txt", "changed")
  test.ok(not ran(dir))
  write(dir, "data/b.txt", "b")
  test.ok(ran(dir))
end)

test("an environment variable: its value", function()
  local dir = case('print(build.env("MODE"))')
  local allow = { "run", "--allow-env" }
  local r = luna(allow, dir, { MODE = "a" })
  test.eq(r.stdout, "ran\na\n1\n")
  test.ok(not ran(dir, { MODE = "a" }, allow))
  test.ok(ran(dir, { MODE = "b" }, allow))
  test.ok(ran(dir, {}, allow)) -- unset
  test.ok(not ran(dir, {}, allow))
end)

test("a module the script required", function()
  local dir = case('require("tools.names")', { ["tools/names.lua"] = "return 1" })
  test.ok(ran(dir))
  test.ok(not ran(dir))
  write(dir, "tools/names.lua", "return 2")
  test.ok(ran(dir))
end)

test("build.input declares a file only a tool reads", function()
  local dir = case('build.input("schema.sql")', { ["schema.sql"] = "a" })
  test.ok(ran(dir))
  test.ok(not ran(dir))
  write(dir, "schema.sql", "b")
  test.ok(ran(dir))
end)

test("[build] and [package] are inputs", function()
  local dir = case("")
  test.ok(ran(dir))
  write(dir, "Luna.toml", helpers.MINIMAL .. '[build]\nallow = ["net"]\n')
  test.ok(ran(dir))
  test.ok(not ran(dir))
  write(dir, "Luna.toml", helpers.MINIMAL:gsub("0.1.0", "0.2.0") .. '[build]\nallow = ["net"]\n')
  test.ok(ran(dir))
end)

test("each mode has its own results", function()
  local dir = case("")
  test.ok(ran(dir)) -- run: debug
  local args = { "build", "-O", "size", "-q" }
  test.ok(ran(dir, nil, args))
  test.ok(not ran(dir, nil, args))
  test.ok(not ran(dir)) -- debug is still current
end)

test("a deleted generated file reruns it", function()
  local dir = case('build.module("a", "return 1")')
  test.ok(ran(dir))
  local cache = helpers.CACHE .. "/script"
  for _, name in ipairs(assert(fs.list(cache))) do
    if name:find("-debug$") then
      for _, slot in ipairs({ "out-a", "out-b" }) do
        local file = ("%s/%s/%s/modules/a.lua"):format(cache, name, slot)
        if fs.exists(file) then assert(fs.remove(file)) end
      end
    end
  end
  test.ok(ran(dir))
end)
