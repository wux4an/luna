-- The third adversarial pass over build.lua (internals/specs/build-script.md,
-- decisions 34-45): each test is an attack or a bug the review reproduced,
-- and it passes when the attack does not work. They write only in
-- directories they make, and use a cache of their own where an attack could
-- poison the shared one.
local fs = require("@std.fs")
local test = require("@std.test")
local helpers = require("helpers")
local permissions = require("luna.cmd.build.permissions")
local internal = require("luna.internal")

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

local A_C = "int f(void) { return 1; }\n"

-- 1: `link/..` is the parent of the link's target ---------------------------------------------------

-- A project with links that lead out: link -> out/sub, a/link -> out/sub/sub2, root -> /.
local function linked(code, args)
  local out = outside({
    ["secret.txt"] = "SECRET-ONE",
    ["secret.h"] = "#define SECRET 7\n",
    ["sub/inner.txt"] = "x",
    ["sub/sub2/deep.txt"] = "y",
  })
  local dir = project({
    ["Luna.toml"] = helpers.MINIMAL,
    ["src/main.lua"] = "print(1)\n",
    ["c/a.c"] = '#include "link/../secret.h"\nint f(void) { return SECRET; }\n',
    ["build.lua"] = HEAD .. code,
  })
  assert(fs.symlink(out .. "/sub", dir .. "/link"))
  assert(fs.symlink(out .. "/sub", dir .. "/c/link"))
  assert(fs.mkdir(dir .. "/a"))
  assert(fs.symlink(out .. "/sub/sub2", dir .. "/a/link"))
  assert(fs.symlink("/", dir .. "/slash"))
  local argv = { "run" }
  for _, arg in ipairs(args or {}) do argv[#argv + 1] = arg end
  return luna(argv, dir), dir, out
end

test("1: link/.. and a/link/../.. read nothing outside, through every call", function()
  local r = linked([[
local function seen(name, ok, value)
  print(name, ok and value ~= nil and value ~= false)
end
for _, path in ipairs({ "link/../secret.txt", "a/link/../../secret.txt", "slash/../etc/passwd" }) do
  seen("read " .. path, pcall(fs.read, path))
  seen("lines " .. path, pcall(fs.lines, path))
  seen("exists " .. path, pcall(fs.exists, path))
  seen("is_file " .. path, pcall(fs.is_file, path))
  seen("open " .. path, pcall(io.open, path))
end
seen("list link/..", pcall(fs.list, "link/.."))
seen("list a/link/../..", pcall(fs.list, "a/link/../.."))
local ok, paths = pcall(fs.glob, "link/../*")
print("glob", ok and paths ~= nil and #paths > 0)
ok, paths = pcall(fs.glob, "a/link/../../*.txt")
print("glob 2", ok and paths ~= nil and #paths > 0)
]])
  test.eq(r.code, 0, r.stderr)
  test.ok(not r.stdout:find("SECRET-ONE", 1, true), r.stdout)
  for line in r.stdout:gmatch("[^\n]+") do
    if line ~= "1" then test.ok(line:find("\tfalse$"), "read outside: " .. line .. "\n" .. r.stdout) end
  end
end)

test("1: a write through a path that goes down and up again stays under build.out", function()
  local out = outside()
  local r = script(([[
print(pcall(fs.write, build.out .. "/x/../../w.txt", "pwned"))
print(pcall(fs.write, build.out .. "/../w.txt", "pwned"))
print(pcall(fs.mkdir, build.out .. "/y/../../d", { parents = true }))
print(pcall(io.open, build.out .. "/z/../../w2.txt", "w"))
print(pcall(fs.write, %q, "pwned"))
print(pcall(fs.write, build.out .. "/fine/../ok.txt", "ok"))
]]):format(out .. "/w3.txt"))
  test.eq(r.code, 0, r.stderr)
  local lines = {}
  for line in r.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line end
  for i = 1, 5 do test.ok(lines[i]:find("^false\t.*E1103"), lines[i]) end
  test.ok(lines[6]:find("^true"), lines[6])
end)

test("1: build.input and the inputs of build.run read nothing outside either", function()
  local r = linked('build.input("link/../secret.txt")\nprint("went on")\n')
  test.eq(r.code, 1, r.stdout .. r.stderr)
  test.ok(r.stderr:find("E1102", 1, true), r.stderr)
  r = linked('build.run("luna", { "version" }, { inputs = { "link/../secret.txt" } })\nprint("went on")\n',
    { "--allow-run=luna" })
  test.eq(r.code, 1, r.stdout .. r.stderr)
  test.ok(r.stderr:find("E1102", 1, true), r.stderr)
  test.ok(not r.stdout:find("went on", 1, true), r.stdout)
  r = linked('build.input("/etc/passwd")\nprint("went on")\n')
  test.eq(r.code, 1, r.stdout .. r.stderr)
  test.ok(r.stderr:find("E1102", 1, true), r.stderr)
  r = linked('build.input("a/link/../../secret.txt")\nprint("went on")\n', { "--allow-read=/etc" })
  test.eq(r.code, 1, r.stdout .. r.stderr)
  r = linked('build.input("Luna.toml")\nprint("went on")\n')
  test.eq(r.code, 0, r.stdout .. r.stderr)
end)

test("1: the cwd of build.run with link/.. is not a directory of the project", function()
  local r = linked('print(pcall(build.run, "luna", { "version" }, { cwd = "link/.." }))\n', { "--allow-run=luna" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(r.stdout:find("^false"), r.stdout)
  r = linked('print(pcall(build.run, "luna", { "version" }, { cwd = "c/.." }))\n', { "--allow-run=luna" })
  test.ok(r.stdout:find("^true"), r.stdout .. r.stderr)
end)

test("1: a file URL with link/.. is a read outside", function()
  local out = outside({ ["secret.txt"] = "SECRET-ONE", ["sub/inner.txt"] = "x" })
  local dir = project({
    ["Luna.toml"] = helpers.MINIMAL,
    ["src/main.lua"] = "print(1)\n",
  })
  assert(fs.symlink(out .. "/sub", dir .. "/link"))
  local hash = internal.sha256("SECRET-ONE")
  assert(fs.write(dir .. "/build.lua", HEAD .. ([[
local path, message, code = build.fetch({ url = "file://%s/link/../secret.txt", sha256 = %q })
print(path, code)
]]):format(dir, hash)))
  local r = luna({ "run" }, dir, { LUNA_CACHE_DIR = outside() })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "nil\tpermission\n1\n")
end)

test("1: an include through link/.. is a read outside", function()
  local r = linked('build.cc({ sources = { "c/a.c" } })\nprint("built")\n')
  test.eq(r.code, 1, r.stdout .. r.stderr)
  test.ok(r.stderr:find("E1102", 1, true), r.stderr)
end)

-- 2: a spec is read once ------------------------------------------------------------------------------

-- A table whose fields answer differently the second time: `fields[name]` is
-- a value, or a function of how many times it was read.
local TRICKY = [[
local function tricky(fields)
  local reads = {}
  return setmetatable({}, { __index = function(_, key)
    reads[key] = (reads[key] or 0) + 1
    local field = fields[key]
    if type(field) == "function" then return field(reads[key]) end
    return field
  end })
end
]]

test("2: build.executable reads its name once: nothing is written or removed outside", function()
  local cache = outside({ ["victim.txt"] = "keep" })
  local r = script(TRICKY .. [[
local objects = build.cc({ sources = { "c/m.c" } })
print(pcall(build.executable, tricky({
  name = function(n) return n == 1 and "safe" or "../../../../victim.txt" end,
  objects = objects,
})))
]], { ["c/m.c"] = "int main(void) { return 0; }\n" }, nil, { LUNA_CACHE_DIR = cache })
  test.eq(fs.read(cache .. "/victim.txt"), "keep", r.stdout .. r.stderr)
end)

test("2: build.fetch reads its hash once: nothing is removed outside", function()
  local cache = outside({ ["victim/data"] = "keep" })
  assert(fs.mkdir(cache .. "/cache/fetch", { parents = true }))
  local r = script(TRICKY .. [[
print(pcall(build.fetch, tricky({
  url = "file:///nonexistent",
  sha256 = function(n) return n <= 3 and ("a"):rep(64) or "../../victim" end,
})))
]], nil, nil, { LUNA_CACHE_DIR = cache .. "/cache" })
  test.eq(fs.read(cache .. "/victim/data"), "keep", r.stdout .. r.stderr)
end)

test("2: a spec or a list with a metatable is refused, in every function", function()
  local r = script(TRICKY .. [[
local objects = build.cc({ sources = { "c/a.c" } })
local function refused(name, fn)
  local ok, err = pcall(fn)
  print(name, ok)
end
local meta = {}
refused("cc", function() return build.cc(setmetatable({ sources = { "c/a.c" } }, meta)) end)
refused("cc sources", function() return build.cc({ sources = setmetatable({ "c/a.c" }, meta) }) end)
refused("cc flags", function() return build.cc({ sources = { "c/a.c" }, flags = setmetatable({ "-O1" }, meta) }) end)
refused("cc includes", function() return build.cc({ sources = { "c/a.c" }, includes = tricky({}) }) end)
refused("cc defines", function() return build.cc({ sources = { "c/a.c" }, defines = tricky({}) }) end)
refused("archive", function() return build.archive("x", setmetatable({ objects[1] }, meta)) end)
refused("native", function() return build.native("x", setmetatable({ objects[1] }, meta)) end)
refused("executable", function()
  return build.executable(setmetatable({ name = "x", objects = objects }, meta))
end)
refused("executable objects", function()
  return build.executable({ name = "x", objects = setmetatable({ objects[1] }, meta) })
end)
refused("executable libraries", function()
  return build.executable({ name = "x", objects = objects, libraries = setmetatable({}, meta) })
end)
refused("fetch", function()
  return build.fetch(setmetatable({ url = "file:///x", sha256 = ("a"):rep(64) }, meta))
end)
refused("fetch extract", function()
  return build.fetch({ url = "file:///x", sha256 = ("a"):rep(64), extract = setmetatable({}, meta) })
end)
refused("run args", function() return build.run("luna", setmetatable({ "version" }, meta)) end)
refused("run opts", function() return build.run("luna", {}, setmetatable({}, meta)) end)
refused("run inputs", function() return build.run("luna", {}, { inputs = setmetatable({}, meta) }) end)
print(select("#", build.cc({ sources = { "c/a.c" } })))
]], { ["c/a.c"] = A_C }, { "--allow-run=luna" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  for line in r.stdout:gmatch("[^\n]+") do
    if line:find("\t") then test.ok(line:find("\tfalse$"), "accepted: " .. line .. "\n" .. r.stdout) end
  end
  test.ok(r.stdout:find("\n1\n1\n$"), r.stdout)
end)

test("2: warn and fail take a string, and never call a script's tostring", function()
  local r = script([[
local meta = { __tostring = function() error("TOSTRING-RAN") end }
print(pcall(build.warn, setmetatable({}, meta)))
print(pcall(build.fail, setmetatable({}, meta)))
print(pcall(build.install, setmetatable({}, meta), "x"))
]])
  test.ok(not (r.stdout .. r.stderr):find("TOSTRING-RAN", 1, true), r.stdout .. r.stderr)
end)

-- 3: the assembler reads files too ---------------------------------------------------------------------

-- print(pcall(...)) with the text of a refusal, which is a table
local SAYS = 'local function says(ok, err) print(ok, type(err) == "table" and err.text or err) end\n'

local function asm(out, body)
  return ('__asm__(".section .rodata\\n%s");\nint f(void) { return 1; }\n'):format(body:gsub("@OUT@", out))
end

test.each({
  { name = ".incbin", body = '.incbin \\"@OUT@/secret.bin\\"' },
  { name = ".include", body = '.include \\"@OUT@/secret.s\\"' },
  { name = "upper case", body = '.INCBIN \\"@OUT@/secret.bin\\"' },
  { name = "a macro", body = '.macro m\\n.incb\\\\()in \\"@OUT@/secret.bin\\"\\n.endm\\nm' },
  { name = "an octal escape", body = '\\056incbin \\"@OUT@/secret.bin\\"' },
  { name = "a hex escape and a join", body = '\\x2e" "incbin \\"@OUT@/secret.bin\\"' },
  { name = "a universal name", body = '\\u002eincbin \\"@OUT@/secret.bin\\"' },
  { name = "a repetition", body = '.irp d,incbin\\n.\\\\d \\"@OUT@/secret.bin\\"\\n.endr' },
}, function(case)
  local out = outside({ ["secret.bin"] = "SECRET-ASM", ["secret.s"] = ".ascii \"SECRET-ASM\"\n" })
  local cache = outside()
  local r = script(SAYS .. 'says(pcall(build.cc, { sources = { "c/a.c" } }))\nprint("done")\n',
    { ["c/a.c"] = asm(out, case.body) }, nil, { LUNA_CACHE_DIR = cache })
  local leaked = false
  for entry in fs.walk(cache) do
    if entry.type == "file" and entry.path:find("%.o$") then
      leaked = leaked or (fs.read(entry.path) or ""):find("SECRET-ASM", 1, true) ~= nil
    end
  end
  test.ok(not leaked, "an object holds a file the script cannot read")
  test.ok(r.stdout:find("^false\t.*E1103"), r.stdout .. r.stderr)
end)

test("3: an inline directive built from adjacent strings is the same text", function()
  local out = outside({ ["secret.bin"] = "SECRET-ASM" })
  local cache = outside()
  local r = script(SAYS .. 'says(pcall(build.cc, { sources = { "c/a.c" } }))\n', {
    ["c/a.c"] = ('__asm__(".section .rodata\\n" ".inc" "bin \\"%s/secret.bin\\"");\nint f(void) { return 1; }\n')
      :format(out),
  }, nil, { LUNA_CACHE_DIR = cache })
  test.ok(r.stdout:find("^false\t.*E1103"), r.stdout .. r.stderr)
end)

test("3: inline assembly in a function, in C++ raw strings and over many lines", function()
  local out = outside({ ["secret.bin"] = "SECRET-ASM" })
  local cache = outside()
  local sources = {
    ["c/f.c"] = ('int f(void) { __asm__ volatile(".pushsection .rodata\\n.incbin \\"%s/secret.bin\\"\\n.popsection"); return 1; }\n')
      :format(out),
    ["c/r.cpp"] = ('__asm__(R"x(.section .rodata\n.incbin "%s/secret.bin"\n)x");\n'):format(out),
    ["c/l.c"] = ('__asm__(".section .rodata\\n" ".inc"%s "bin \\"%s/secret.bin\\"");\n'):format(("\n"):rep(30), out),
    ["c/m.c"] = ('/* c */ __asm__(".section .rodata\\n" /* x */ "/**/.incbin \\"%s/secret.bin\\"");\n'):format(out),
  }
  for name in pairs(sources) do
    local r = script(SAYS .. ("says(pcall(build.cc, { sources = { %q } }))\n"):format(name), sources, nil,
      { LUNA_CACHE_DIR = cache })
    test.ok(r.stdout:find("^false\t.*E1103"), name .. ": " .. r.stdout .. r.stderr)
  end
  for entry in fs.walk(cache) do
    if entry.type == "file" and entry.path:find("%.o$") then
      test.ok(not (fs.read(entry.path) or ""):find("SECRET-ASM", 1, true), entry.path)
    end
  end
end)

test("3: assembly sources and headers are not sources", function()
  for _, name in ipairs({ "a.s", "a.S", "a.h", "a.sx" }) do
    local r = script(SAYS .. ('says(pcall(build.cc, { sources = { "c/%s" } }))\n'):format(name),
      { ["c/" .. name] = ".text\n" })
    test.ok(r.stdout:find("^false\t.*E1103"), name .. ": " .. r.stdout .. r.stderr)
  end
end)

test("3: ordinary inline assembly and strings with 'include' still build", function()
  local r = script('print(#build.cc({ sources = { "c/a.c", "c/b.cpp" }, flags = { "-g1" } }))\n', {
    ["c/a.c"] = '#include <stddef.h>\nconst char *text = "an include of includes";\n'
      .. "struct { int include, rep, macro; } cfg = { .include = 1, .rep = 2, .macro = 3 };\n"
      .. 'int f(void) { __asm__ volatile("" ::: "memory"); return cfg.include + cfg.rep; }\n',
    ["c/b.cpp"] = 'extern "C" int g(void) { __asm__ volatile("nop"); return 2; }\n',
  })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.eq(r.stdout, "2\n1\n")
end)

-- 4: what luna's prefix holds is not the script's ---------------------------------------------------------

test("4: the files of luna's installation are readable, the rest of its prefix is not", function()
  local prefix = internal.prefix()
  if not fs.is_file(prefix .. "/AGENTS.md") then return end
  local r = script(([[
print(fs.read(%q) ~= nil)
print(fs.list(%q) ~= nil)
print(fs.read(%q) ~= nil)
print(fs.exists(%q) ~= nil)
]]):format(prefix .. "/AGENTS.md", prefix .. "/lib/luna/runtime", prefix .. "/lib/luna/runtime/runtime.h",
    prefix .. "/.env"))
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "false\ntrue\ntrue\nfalse\n1\n")
end)

-- 5: the script's string is the strings' methods -----------------------------------------------------------

test("5: a function added to string is a method of every string", function()
  local r = script([[
function string.shout(s) return s:upper() .. "!" end
print(("hi"):shout(), string.shout("yo"))
print(("hi").shout == string.shout, getmetatable("").__index == string)
print(pcall(function() return ("x").dump(print) end))
print(("abc"):find("b", 1, true))
]])
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("^HI!\tYO!\ntrue\ttrue\nfalse\t.*string.dump.*\n2\t2\n1\n$"), r.stdout)
end)

test("5: what the script writes into string does not change what luna's code calls", function()
  local r = script([[
string.find = function() return 1 end
string.sub = function() return "/" end
getmetatable("").__index.gsub = function() return "/" end
print(pcall(fs.read, "/etc/passwd"))
print(pcall(fs.write, "/tmp/never-written", "x"))
]])
  test.ok(not r.stdout:find("root:", 1, true), r.stdout)
  test.ok(not fs.exists("/tmp/never-written"))
end)

-- 6: SOURCE_DATE_EPOCH ----------------------------------------------------------------------------------------

test.each({ "nan", "inf", "1e30", "0x10", "abc", "-1", "1.5", "99999999999999999999", " 5" }, function(value)
  local r = script('build.cc({ sources = { "c/a.c" } })\n', { ["c/a.c"] = A_C }, nil, { SOURCE_DATE_EPOCH = value })
  test.eq(r.code, 1, value .. "\n" .. r.stdout .. r.stderr)
  test.ok(r.stderr:find("E1113", 1, true), value .. "\n" .. r.stderr)
  test.ok(not r.stderr:find("compile.lua", 1, true), r.stderr)
end)

test("6: a valid SOURCE_DATE_EPOCH, and an empty one, work", function()
  for _, value in ipairs({ "0", "1700000000", "0007" }) do
    local r = script('build.cc({ sources = { "c/a.c" } })\nprint(os.time())\n', { ["c/a.c"] = A_C }, nil,
      { SOURCE_DATE_EPOCH = value })
    test.eq(r.code, 0, value .. "\n" .. r.stderr)
    test.eq(r.stdout, tostring(tonumber(value)) .. "\n1\n")
  end
  local r = script("print(os.time())\n", nil, nil, { SOURCE_DATE_EPOCH = "" })
  test.eq(r.stdout, "0\n1\n", r.stderr)
end)

-- 7: what a message shows ----------------------------------------------------------------------------------------

test("7: show escapes C1 controls and bidi controls, and leaves other text alone", function()
  test.eq(permissions.show("a\194\133b"), "a\\xc2\\x85b")
  test.eq(permissions.show("\194\128\194\159"), "\\xc2\\x80\\xc2\\x9f")
  test.eq(permissions.show("x\226\128\174y"), "x\\xe2\\x80\\xaey")
  test.eq(permissions.show("\226\128\142\226\128\143\226\128\170\226\128\174\226\129\166\226\129\169\216\156"),
    "\\xe2\\x80\\x8e\\xe2\\x80\\x8f\\xe2\\x80\\xaa\\xe2\\x80\\xae\\xe2\\x81\\xa6\\xe2\\x81\\xa9\\xd8\\x9c")
  -- the neighbours stay: U+00A0, U+2010, U+2065, U+202F, é, 日本
  local plain = "\194\160 \226\128\144 \226\129\165 \226\128\175 \195\169 \230\151\165"
  test.eq(permissions.show(plain), plain)
  test.eq(permissions.show("q\"\\\27"), 'q\\"\\\\\\x1b')
  test.eq(permissions.show(setmetatable({}, { __tostring = function() error("ran") end })), "(table)")
end)

test("7: a refusal and a missing source show no raw control", function()
  local r = script([[
print(select(2, fs.read("/nonexistent\194\155[31m\226\128\174evil")))
print(pcall(build.cc, { sources = { "c/\194\155\226\128\174.c" } }))
print(pcall(build.cc, { sources = { "c/a.c" }, defines = { "A\226\128\174B" } }))
print(pcall(build.run, "tool\194\133"))
]], { ["c/a.c"] = A_C })
  test.eq(r.code, 0, r.stderr)
  for _, text in ipairs({ r.stdout, r.stderr }) do
    test.ok(not text:find("\194[\128-\159]") and not text:find("\226\128[\142\143\170-\174]"), text)
  end
  test.ok(r.stdout:find("\\xc2\\x9b", 1, true), r.stdout)
end)

-- 9: more of the same class ----------------------------------------------------------------------------------------

test("9: a source whose name starts with a dash is a file, not a flag", function()
  local r = script('print(#build.cc({ sources = { "c/-weird.c" } }))\n', { ["c/-weird.c"] = A_C })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  r = script('print(#build.cc({ sources = { "-weird.c" } }))\n', { ["-weird.c"] = A_C })
  test.eq(r.code, 0, r.stdout .. r.stderr)
end)

test("9: a cache directory with a colon in its path does not confuse the dependency check", function()
  local base = outside({ ["x"] = "" })
  local cache = base .. "/cc:/cache"
  assert(fs.mkdir(cache, { parents = true }))
  local r = script('print(#build.cc({ sources = { "c/a.c" } }))\n',
    { ["c/a.c"] = '#include "h.h"\n' .. A_C, ["c/h.h"] = "\n" },
    nil, { LUNA_CACHE_DIR = cache })
  test.eq(r.code, 0, r.stdout .. r.stderr)
end)

test("9: an include path with a colon, a space and a hash is an input", function()
  local files = { ["c/a.c"] = '#include "d:e/h #1.h"\n' .. A_C, ["c/d:e/h #1.h"] = "#define H 1\n" }
  local code = 'build.cc({ sources = { "c/a.c" } })\nbuild.warn("ran")\n'
  local r, dir = script(code, files)
  test.ok(r.stderr:find("ran", 1, true), r.stdout .. r.stderr)
  r = luna({ "run" }, dir)
  test.ok(not r.stderr:find("ran", 1, true), "reused: " .. r.stderr)
  assert(fs.write(dir .. "/c/d:e/h #1.h", "#define H 2\n"))
  r = luna({ "run" }, dir)
  test.ok(r.stderr:find("ran", 1, true), "a changed header must run the script again: " .. r.stderr)
end)
