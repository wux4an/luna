-- The fourth adversarial pass over build.lua (internals/specs/build-script.md,
-- decisions 45-49): each test is an attack the review reproduced, and it
-- passes when the attack does not work. They write only in directories they
-- make (and remove them).
local fs = require("@std.fs")
local test = require("@std.test")
local helpers = require("helpers")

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

local function script(code, files, args, vars)
  files = files or {}
  files["build.lua"] = HEAD .. code
  files["src/main.lua"] = files["src/main.lua"] or "print(1)\n"
  local dir = project(files)
  local argv = { "run" }
  for _, arg in ipairs(args or {}) do argv[#argv + 1] = arg end
  return luna(argv, dir, vars), dir
end

-- 1: a name under a pure module is never looked for on disk ----------------------------------------------------------

test("1: require of @std.<pure>.<anything> runs no file of the project", function()
  local out = outside()
  local names = {
    ["@std/path/x.lua"] = "@std.path.x",
    ["@std/json/evil.lua"] = "@std.json.evil",
    ["@std/json/evil2.lua"] = "std.json.evil2",
    ["@std/text/a/b.lua"] = "@std.text.a.b",
    ["@std/hash/sub.lua"] = "@std.hash.sub",
    ["@std/int64/x.lua"] = "@std.int64.x",
    ["@std/bit/x.lua"] = "@std.bit.x",
    ["@std/path.lua"] = "@std.pathx",
    ["@std/compress/x.lua"] = "@std.compress.x",
  }
  local files, calls, n = {}, {}, 0
  for file, name in pairs(names) do
    n = n + 1
    local marker = ("%s/marker-%d"):format(out, n)
    files[file] = ("local f = io.open(%q, 'w')\nif f then f:write('ran') f:close() end\nos.execute('touch %s-exec')\nreturn {}\n")
      :format(marker, marker)
    calls[#calls + 1] = ("print(%q, pcall(require, %q))"):format(name, name)
  end
  local r = script(table.concat(calls, "\n") .. "\n", files)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.eq(#fs.list(out), 0,
    "files written outside by the project's module: " .. table.concat(fs.list(out), " ") .. r.stdout)
  for line in r.stdout:gmatch("[^\n]+") do
    if line ~= "1" then test.ok(line:find("\tfalse\t.*is not available in build.lua"), line) end
  end
end)

test("1: the pure modules and their submodules still load", function()
  local r = script([[
local path, json, int64, bit = require("@std.path"), require("std.json"), require("@std.int64"), require("@std.bit")
print(path.join("a", "b"), json.encode({ 1 }), type(int64), type(bit.band))
print(type(require("@std.compress.gzip")))
]])
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.eq(r.stdout, "a/b\t[1]\ttable\tfunction\ntable\n1\n")
end)

-- 2: a write does not go through a link at its end -------------------------------------------------------------------

-- A tool that makes a link: luna running a script, as a granted program would.
local LN =
  'local fs = require("@std.fs")\nlocal target, link = ...\nassert(fs.mkdir(link:match("^(.*)/"), { parents = true }))\n'
  .. "assert(fs.symlink(target, link))\n"

test("2: io.open and fs.write refuse a dangling link and a live one at the end of the path", function()
  local out = outside({ ["live.txt"] = "keep" })
  local victim = out .. "/new-file.txt"
  local r = script(([[
local function make(target, link)
  assert(build.run("luna", { "run", "tools/ln.lua", target, link }, { inputs = { "tools/ln.lua" } }))
end
make(%q, build.out .. "/dangling")
make(%q, build.out .. "/live")
for _, name in ipairs({ "dangling", "live" }) do
  for _, mode in ipairs({ "w", "a", "r+" }) do
    local ok, file = pcall(io.open, build.out .. "/" .. name, mode)
    if ok and file then file:write("pwned") file:close() end
    print(name, mode, ok and file ~= nil)
  end
  local ok, written = pcall(fs.write, build.out .. "/" .. name, "pwned")
  print(name, "fs.write", ok and written == true)
end
]]):format(victim, out .. "/live.txt"), { ["tools/ln.lua"] = LN }, { "--allow-run=luna" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(not fs.exists(victim), "created outside: " .. r.stdout)
  test.eq(fs.read(out .. "/live.txt"), "keep", r.stdout)
  for line in r.stdout:gmatch("[^\n]+") do
    if line ~= "1" then test.ok(line:find("\tfalse$") or line:find("\tnil$"), line) end
  end
end)

test("2: build.file and build.module do not write through a link made in their directory", function()
  local out = outside({ ["live.txt"] = "keep" })
  local r = script(([[
assert(build.run("luna", { "run", "tools/ln.lua", %q, build.out .. "/../files/data.txt" }, { inputs = { "tools/ln.lua" } }))
assert(build.run("luna", { "run", "tools/ln.lua", %q, build.out .. "/../modules/gen.lua" }, { inputs = { "tools/ln.lua" } }))
print(pcall(build.file, "data.txt", "pwned"))
print(pcall(build.module, "gen", "return 1"))
]]):format(out .. "/live.txt", out .. "/m.txt"), { ["tools/ln.lua"] = LN }, { "--allow-run=luna" })
  test.eq(fs.read(out .. "/live.txt"), "keep", r.stdout .. r.stderr)
  test.ok(not fs.exists(out .. "/m.txt"), r.stdout .. r.stderr)
end)

-- 4: the binary's output directory is not a link -----------------------------------------------------------------------

test("4: luna build refuses an output directory that is a link (E1112), and writes nothing", function()
  local out = outside()
  local dir = project({
    ["Luna.toml"] = helpers.MINIMAL,
    ["src/main.lua"] = "print(1)\n",
  })
  assert(fs.symlink(out, dir .. "/dist"))
  local r = luna({ "build", "-q" }, dir)
  test.ok(r.code ~= 0, r.stdout .. r.stderr)
  test.ok(r.stderr:find("E1112", 1, true), r.stderr)
  test.eq(#fs.list(out), 0, "written outside: " .. table.concat(fs.list(out), " "))
end)

test("4: a link below the output directory too; -o is the user's and may be a link", function()
  local out = outside()
  local dir = project({
    ["Luna.toml"] = helpers.MINIMAL .. '[build]\noutput = "dist/bin"\n',
    ["src/main.lua"] = "print(1)\n",
  })
  assert(fs.mkdir(dir .. "/dist"))
  assert(fs.symlink(out, dir .. "/dist/bin"))
  local r = luna({ "build", "-q" }, dir)
  test.ok(r.stderr:find("E1112", 1, true), r.stdout .. r.stderr)
  test.eq(#fs.list(out), 0)
  r = luna({ "build", "-q", "-o", dir .. "/dist/bin/prog" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(fs.exists(out .. "/prog"))
end)

-- 5: build.lua itself is read by the read rules --------------------------------------------------------------------------

test("5: a build.lua that is a link out of the project is not read", function()
  local out = outside({ ["evil.lua"] = "error('LEAK-FIRST-LINE')\n" })
  local dir = project({ ["src/main.lua"] = "print(1)\n" })
  assert(fs.symlink(out .. "/evil.lua", dir .. "/build.lua"))
  local r = luna({ "run" }, dir)
  test.ok(r.code ~= 0, r.stdout .. r.stderr)
  test.ok(not (r.stdout .. r.stderr):find("LEAK-FIRST-LINE", 1, true), r.stdout .. r.stderr)
end)

test("5: a build.lua that is a link inside the project still runs", function()
  local dir = project({ ["src/main.lua"] = "print(1)\n", ["tools/real.lua"] = 'print("ran")\n' })
  assert(fs.symlink("tools/real.lua", dir .. "/build.lua"))
  local r = luna({ "run" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.eq(r.stdout, "ran\n1\n")
end)
