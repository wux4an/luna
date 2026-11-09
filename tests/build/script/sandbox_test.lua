-- The sandbox of build.lua (internals/specs/build-script.md): what the script
-- cannot do, one test per refusal, and what stays the same on every run.
local fs = require("@std.fs")
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

-- Runs `code` as the script of a project, after a line that makes `build`.
local function script(code, files, args, vars)
  files = files or {}
  files["build.lua"] = 'local build = require("@std.build")\n' .. code
  files["src/main.lua"] = files["src/main.lua"] or "print(1)\n"
  local dir = project(files)
  local argv = { "run" }
  for _, arg in ipairs(args or {}) do argv[#argv + 1] = arg end
  return luna(argv, dir, vars), dir
end

-- The script is refused: the build stops with E1103 and a message that names `what`.
local function refused(code, what, files)
  local r = script(code, files)
  test.eq(r.code, 1, code)
  test.ok(r.stderr:find("E1103", 1, true), code .. "\n" .. r.stderr)
  test.ok(r.stderr:find(what, 1, true), code .. "\n" .. r.stderr)
end

test.each({
  { name = "io.popen", code = 'io.popen("echo hi")', what = "io.popen" },
  { name = "os.execute", code = 'os.execute("echo hi")', what = "os.execute" },
  { name = "os.exit", code = "os.exit(0)", what = "os.exit" },
  { name = "os.getenv", code = 'os.getenv("HOME")', what = "build.env" },
  { name = "os.remove", code = 'os.remove("x")', what = "os.remove" },
  { name = "package.loadlib", code = 'package.loadlib("x", "y")', what = "package" },
  { name = "debug", code = "debug.getinfo(1)", what = "debug" },
  { name = "debug as a value", code = "local d = debug", what = "debug" },
  { name = "getfenv", code = "getfenv(print)", what = "getfenv" },
  { name = "setfenv", code = "setfenv(1, {})", what = "setfenv" },
  { name = "dofile", code = 'dofile("x.lua")', what = "dofile" },
  { name = "loadfile", code = 'loadfile("x.lua")', what = "loadfile" },
  { name = "bytecode in loadstring", code = 'loadstring("\\27Lua")', what = "bytecode" },
  {
    name = "bytecode in load",
    code = 'local parts = { "\\27Lua" }\nload(function() return table.remove(parts) end)',
    what = "bytecode",
  },
  { name = "string.dump", code = "string.dump(print)", what = "string.dump" },
  { name = "newproxy", code = "newproxy(true)", what = "newproxy" },
  { name = "io.tmpfile", code = "io.tmpfile()", what = "io.tmpfile" },
  { name = "io.stdin", code = "io.read()", what = "io.read" },
  { name = "@std.process", code = 'require("@std.process")', what = "@std.process" },
  { name = "std.process", code = 'require("std.process")', what = "@std.process" },
  { name = "@std.net", code = 'require("@std.net")', what = "@std.net" },
  { name = "@std.env", code = 'require("@std.env")', what = "@std.env" },
  { name = "@std.time", code = 'require("@std.time")', what = "@std.time" },
  { name = "@std.crypto", code = 'require("@std.crypto")', what = "@std.crypto" },
  { name = "@std.fs.native", code = 'require("@std.fs.native")', what = "@std.fs.native" },
  { name = "luna internals", code = 'require("luna.cmd.build.results")', what = "luna.cmd.build.results" },
  { name = "luna.internal", code = 'require("luna.internal")', what = "luna.internal" },
}, function(case)
  refused(case.code, case.what)
end)

test("a refusal raised inside a project module of the script is the same", function()
  refused('require("tools.x")', "io.popen", { ["tools/x.lua"] = 'io.popen("echo hi")' })
  refused('require("tools.x")', "debug", { ["tools/x.lua"] = "return debug" })
end)

test("a refusal can be caught, and says where it came from", function()
  local r = script(
    'local ok, err = pcall(function() return io.popen("x") end)\nprint(ok, tostring(err):match("io.popen"))\n')
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "false\tio.popen\n1\n")
end)

test("the pure @std modules are there", function()
  local r = script([[
local json = require("@std.json")
local path = require("std.path")
print(json.encode({ a = 1 }), path.join("a", "b"), require("@std.text") ~= nil)
]])
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, '{"a":1}\ta/b\ttrue\n1\n')
end)

test("the standard library the script has is a copy", function()
  local r = script([[
local mt = getmetatable("")
mt.__index.rep = nil
string.upper = nil
table.insert = nil
math.floor = nil
print(("ab"):rep(2))
]])
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "abab\n1\n")
  r = script("_G.x = 1\nprint(_G._G == _G, x)")
  test.eq(r.stdout, "true\t1\n1\n")
end)

test("reads are inside the project (and luna's files); the refusal is nil, message, code", function()
  local r = script([[
print(fs_read and 1)
local fs = require("@std.fs")
print(fs.read("data.txt"))
print(io.open("data.txt"):read("*a"))
local text, message, code = fs.read("/etc/passwd")
print(text, code, message:find("E1102", 1, true) ~= nil)
local handle, io_message, errno = io.open("/etc/passwd")
print(handle, errno, io_message:find("E1102", 1, true) ~= nil)
print(fs.read("../outside.txt"))
print(fs.exists("/"), fs.is_dir("/tmp"))
print(fs.list("/etc"))
print(fs.glob("/etc/*"))
]], { ["data.txt"] = "inside" })
  test.eq(r.code, 0, r.stderr)
  local lines = {}
  for line in r.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line end
  test.eq(lines[1], "nil")
  test.eq(lines[2], "inside")
  test.eq(lines[3], "inside")
  test.eq(lines[4], "nil\tpermission\ttrue")
  test.eq(lines[5], "nil\t13\ttrue")
  test.ok(lines[6]:find("^nil\t"), lines[6])
  test.ok(lines[7]:find("^nil\tnil\t") or lines[7]:find("^false\tfalse"), lines[7])
  test.ok(lines[8]:find("^nil\t"), lines[8])
  test.ok(lines[9]:find("^nil\t"), lines[9])
end)

test("a link inside the project does not lead out of it", function()
  local dir = project({ ["data.txt"] = "inside", ["src/main.lua"] = "print(1)" })
  assert(fs.symlink("/etc/passwd", dir .. "/link"))
  assert(fs.symlink("/etc", dir .. "/linkdir"))
  assert(fs.write(dir .. "/build.lua", [[
local fs = require("@std.fs")
print(fs.read("link"))
print(fs.read("linkdir/passwd"))
print(io.open("link"))
]]))
  local r = luna({ "run" }, dir)
  test.eq(r.code, 0, r.stderr)
  for line in r.stdout:gmatch("[^\n]+") do
    if line ~= "1" then test.ok(line:find("^nil\t"), line) end
  end
end)

test("writes are only under build.out: anywhere else raises E1103", function()
  local r, dir = script([[
local fs = require("@std.fs")
print(fs.write(build.out .. "/sub/x.txt", "ok", { parents = true }))
print(fs.read(build.out .. "/sub/x.txt"))
local f = assert(io.open(build.out .. "/y.txt", "w")); f:write("y"); f:close()
print(io.open(build.out .. "/y.txt"):read("*a"))
local function refused(fn)
  local ok, err = pcall(fn)
  print(ok, tostring(err):find("E1103", 1, true) ~= nil)
end
refused(function() return fs.write("data.txt", "changed") end)
refused(function() return io.open("new.txt", "w") end)
refused(function() return fs.mkdir("newdir") end)
refused(function() return fs.remove("data.txt") end)
refused(function() return fs.write("/tmp/luna-sandbox-escape.txt", "x") end)
refused(function() return fs.write(build.out .. "/../escape.txt", "x") end)
]], { ["data.txt"] = "keep" })
  test.eq(r.code, 0, r.stderr)
  local lines = {}
  for line in r.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line end
  test.eq(lines[1], "true")
  test.eq(lines[2], "ok")
  test.eq(lines[3], "y")
  for i = 4, 9 do test.eq(lines[i], "false\ttrue", lines[i]) end
  test.eq(fs.read(dir .. "/data.txt"), "keep")
  test.ok(not fs.exists(dir .. "/new.txt") and not fs.exists(dir .. "/newdir"))
  test.ok(not fs.exists("/tmp/luna-sandbox-escape.txt"))
end)

test("a link under build.out does not lead out of it", function()
  local target = assert(fs.realpath(assert(fs.temp_dir({ prefix = "luna-link-target-" }))))
  -- The script cannot make a link: a program it built (run:mklink) does.
  local r = script(([[
local fs = require("@std.fs")
local tool = build.executable({ name = "mklink", objects = build.cc({ sources = { "c/mklink.c" }, host = true }), host = true })
assert(build.run(tool, { %q, build.out .. "/link" }))
local ok, err = pcall(fs.write, build.out .. "/link/escape.txt", "x")
print(ok, tostring(err):find("E1103", 1, true) ~= nil)
]]):format(target), {
    ["c/mklink.c"] = "#include <unistd.h>\nint main(int argc, char **argv) { return symlink(argv[1], argv[2]); }\n",
  }, { "--allow-run=mklink" })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "false\ttrue\n1\n")
  test.ok(not fs.exists(target .. "/escape.txt"))
  fs.remove(target, { recursive = true })
end)

test("the clock and randomness are fixed", function()
  local code = [[
print(os.time(), os.date("%Y-%m-%d %H:%M:%S"), os.clock())
print(math.random(), math.random(10), math.random(5, 6))
math.randomseed(42)
print(math.random(1000))
]]
  local first = script(code)
  test.eq(first.code, 0, first.stderr)
  local second = script(code .. "\n")
  test.eq(second.stdout, first.stdout)
  test.ok(first.stdout:find("^0\t1970%-01%-01 00:00:00\t0\n"), first.stdout)
  local epoch = script(code, nil, nil, { SOURCE_DATE_EPOCH = "86400" })
  test.ok(epoch.stdout:find("^86400\t1970%-01%-02 00:00:00\t0\n"), epoch.stdout)
end)
