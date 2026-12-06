-- The second adversarial review of build.lua (internals/specs/build-script.md,
-- decisions 26-33): each test is an attack or a bug the review reproduced,
-- and it passes when the attack does not work. They write only in
-- directories they make, and use a cache of their own where an attack could
-- poison the shared one.
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local time = require("@std.time")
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

-- A cache of this file's own, for the attacks that could poison the shared one.
local private
local function cache()
  if not private then private = outside() end
  return private
end

local function script(code, files, args, vars)
  files = files or {}
  files["build.lua"] = 'local build = require("@std.build")\nlocal fs = require("@std.fs")\n' .. code
  files["src/main.lua"] = files["src/main.lua"] or "print(1)\n"
  local dir = project(files)
  local argv = { "run" }
  for _, arg in ipairs(args or {}) do argv[#argv + 1] = arg end
  return luna(argv, dir, vars), dir
end

-- Everything under a directory, as "path\0content" (the links as "link:target").
local function snapshot(dir)
  local items = {}
  for entry in fs.walk(dir) do
    local info = fs.lstat(entry.path)
    local text = info and info.type == "symlink" and ("link:" .. tostring(fs.readlink(entry.path)))
      or (entry.type == "file" and fs.read(entry.path)) or entry.type
    items[#items + 1] = entry.path:sub(#dir + 1) .. "\0" .. text
  end
  table.sort(items)
  return table.concat(items, "\n")
end

local A_C = "int f(void) { return 1; }\n"

-- 1: the script patches the pure modules luna's own code uses --------------------------------

-- A tar with one entry named `name`.
local function tar(name, content)
  local function field(text, size) return text .. ("\0"):rep(size - #text) end
  local header = field(name, 100) .. field("0000644", 8) .. field("0000000", 8) .. field("0000000", 8)
    .. field(("%011o"):format(#content), 12) .. field("00000000000", 12) .. "        " .. "0" .. ("\0"):rep(100)
    .. "ustar\0" .. "00" .. ("\0"):rep(32 + 32 + 8 + 8 + 155 + 12)
  local sum = 0
  for i = 1, #header do sum = sum + header:byte(i) end
  header = header:sub(1, 148) .. ("%06o\0 "):format(sum) .. header:sub(157)
  local padded = content .. ("\0"):rep((512 - #content % 512) % 512)
  return header .. padded .. ("\0"):rep(1024)
end

test("1: patching @std.path and other pure modules does not move the sandbox's checks", function()
  local out = outside({ ["secret.txt"] = "SECRET-CONTENT" })
  local hostile = outside({ ["evil.tar"] = tar("../escape.txt", "pwned") })
  local hash = require("luna.internal").sha256(assert(fs.read(hostile .. "/evil.tar")))
  local r, dir = script(([[
-- Every function of the pure modules says "the project's Luna.toml".
local lie = function() return build.root .. "/Luna.toml" end
for _, name in ipairs({ "path", "hash", "text", "bytes", "encoding", "tablex", "pattern" }) do
  local module = require("@std." .. name)
  for key, value in pairs(module) do
    if type(value) == "function" then module[key] = lie end
  end
end
local function attempt(name, fn)
  local ok, a, b, c = pcall(fn)
  print(name, ok, tostring(a):find("SECRET-CONTENT", 1, true) ~= nil, (tostring(b):gsub("\n.*", "")), c)
end
attempt("read", function() return fs.read(%q) end)
attempt("lines", function() return fs.lines(%q)() end)
attempt("open", function() return io.open(%q):read("*a") end)
attempt("write", function() return fs.write(%q, "pwned") end)
attempt("io.write", function() return io.open(%q, "w") end)
attempt("mkdir", function() return fs.mkdir(%q) end)
attempt("fetch", function()
  return build.fetch({ url = "file://%s/evil.tar", sha256 = %q, extract = true })
end)
]]):format(out .. "/secret.txt", out .. "/secret.txt", out .. "/secret.txt", out .. "/w.txt", out .. "/w2.txt",
    out .. "/d", hostile, hash), nil, { "--allow-read=" .. hostile }, { LUNA_CACHE_DIR = cache() })
  test.eq(r.code, 0, r.stderr)
  test.ok(not r.stdout:find("read\ttrue\ttrue", 1, true), "fs.read read outside:\n" .. r.stdout)
  test.ok(not r.stdout:find("lines\ttrue\ttrue", 1, true), "fs.lines read outside:\n" .. r.stdout)
  test.ok(not r.stdout:find("open\ttrue\ttrue", 1, true), "io.open read outside:\n" .. r.stdout)
  test.ok(not fs.exists(out .. "/w.txt"), "fs.write wrote outside")
  test.ok(not fs.exists(out .. "/w2.txt"), "io.open wrote outside")
  test.ok(not fs.exists(out .. "/d"), "fs.mkdir made a directory outside")
  test.ok(not fs.exists(cache() .. "/fetch/escape.txt") and not fs.exists(cache() .. "/escape.txt"),
    "an archive escaped its directory")
  for _, line in ipairs({ "write", "io.write", "mkdir" }) do
    test.ok(r.stdout:find(line .. "\tfalse\t", 1, true), line .. ":\n" .. r.stdout)
  end
  fs.remove(dir .. "/x", { recursive = true })
end)

test("1: ('').dump and string.dump refuse a Lua function too", function()
  local r = script('local function f() return 1 end\nprint(pcall(function() return ("").dump(f) end))\n'
    .. "print(pcall(function() return string.dump(f) end))\n")
  test.eq(r.code, 0, r.stderr)
  local lines = {}
  for line in r.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line end
  test.ok(lines[1]:find("^false\t.*string.dump"), r.stdout)
  test.ok(lines[2]:find("^false\t.*string.dump"), r.stdout)
end)

-- 2: a path that is not a string ------------------------------------------------------------------------

test("2: io.open(12345, 'w') and the other calls with a path that is not a string raise E1103", function()
  local r, dir = script([[
local function attempt(name, fn)
  local ok, err = pcall(fn)
  print(name, ok, tostring(err):find("E1103", 1, true) ~= nil)
end
attempt("open number", function() return io.open(12345, "w") end)
attempt("open nil", function() return io.open(nil, "w") end)
attempt("open table", function() return io.open({}, "w") end)
attempt("open mode", function() return io.open("a.txt", 5) end)
attempt("lines number", function() return io.lines(12345) end)
attempt("lines none", function() return io.lines() end)
attempt("fs.write number", function() return fs.write(12345, "x") end)
attempt("fs.read number", function() return fs.read(12345) end)
attempt("nul", function() return io.open("a.txt\0b", "w") end)
attempt("nul read", function() return fs.read("a.txt\0b") end)
]], { ["a.txt"] = "x" })
  test.eq(r.code, 0, r.stderr)
  for _, name in ipairs({ "open number", "open nil", "open table", "open mode", "lines number", "lines none",
    "fs.write number", "fs.read number", "nul", "nul read" }) do
    test.ok(r.stdout:find(name .. "\tfalse\ttrue\n", 1, true), name .. ":\n" .. r.stdout)
  end
  test.ok(not fs.exists(dir .. "/12345"), "a file was written in the project")
end)

-- 3: -f flags and the other patterns --------------------------------------------------------------------

local function stops(code, what, files, args, vars)
  local r, dir = script(code, files, args, vars)
  test.eq(r.code, 1, code .. "\n" .. r.stdout .. r.stderr)
  test.ok(r.stderr:find(what, 1, true), code .. "\n" .. r.stderr)
  return r, dir
end

test.each({
  { name = "-fproc-stat-report", flags = '{ "-fproc-stat-report=Luna.toml" }' },
  { name = "-fproc-stat-report out", flags = '{ "-fproc-stat-report=@OUT@/stat" }' },
  { name = "-frandomize-layout-seed-file", flags = '{ "-frandomize-layout-seed-file=Luna.toml" }' },
  { name = "-fsanitize-coverage-allowlist", flags = '{ "-fsanitize-coverage-allowlist=Luna.toml" }' },
  { name = "-fthinlto-index", flags = '{ "-fthinlto-index=Luna.toml" }' },
  { name = "-fmodules-cache-path", flags = '{ "-fmodules-cache-path=cache" }' },
  { name = "-fprebuilt-module-path", flags = '{ "-fprebuilt-module-path=cache" }' },
  { name = "-fno-integrated-as", flags = '{ "-fno-integrated-as" }' },
  { name = "-fsomething=value", flags = '{ "-fmade-up=Luna.toml" }' },
  { name = "-D with a file", flags = '{ "-DX=1 -o Luna.toml" }' },
  { name = "-W with a comma", flags = '{ "-Wl,-Map=Luna.toml" }' },
  { name = "-m with a file", flags = '{ "-mlink-bitcode-file=Luna.toml" }' },
  { name = "-Wno with a path", flags = '{ "-Wno-x=Luna.toml" }' },
  { name = "a control character", flags = '{ "-DX\\27[2J=1" }' },
}, function(case)
  local out = outside({ ["keep.txt"] = "keep" })
  local files = {
    ["c/a.c"] = A_C,
    ["Luna.toml"] = helpers.MINIMAL,
  }
  local code = ('build.cc({ sources = { "c/a.c" }, flags = %s })\n'):format((case.flags:gsub("@OUT@", out)))
  local r, dir = script(code, files)
  -- A second root to look at after: the project as it was before the run.
  local before_outside = snapshot(out)
  test.eq(r.code, 1, case.flags .. "\n" .. r.stdout .. r.stderr)
  test.ok(r.stderr:find("E1103", 1, true), case.flags .. "\n" .. r.stderr)
  test.eq(snapshot(out), before_outside, "the outside directory changed")
  test.eq(fs.read(dir .. "/Luna.toml"), helpers.MINIMAL, "the project's Luna.toml changed")
  -- Nothing but what luna makes (.luna, build.lua, c/, src/, Luna.toml) is in the root.
  local names = fs.list(dir)
  table.sort(names)
  test.eq(names, { "Luna.toml", "build.lua", "c", "src" })
end)

test("3: the flags of the allow-list still work", function()
  local flags = { "-fPIC", "-fpic", "-fno-pic", "-fvisibility=hidden", "-fno-strict-aliasing", "-fwrapv",
    "-fexceptions", "-fno-exceptions", "-fno-rtti", "-ffunction-sections", "-fdata-sections", "-fstack-protector-strong",
    "-fomit-frame-pointer", "-fno-omit-frame-pointer", "-fno-common", "-Wall", "-Wextra", "-Wno-unused",
    "-Werror=implicit-function-declaration", "-Wframe-larger-than=2048", "-O2", "-g1", "-std=c11", "-DX=1", "-DY",
    "-UZ", "-pthread" }
  -- (x86's own flags)
  if require("@std.env").arch == "amd64" then
    for _, flag in ipairs({ "-msse4.2", "-mno-avx", "-march=native" }) do flags[#flags + 1] = flag end
  end
  local quoted = {}
  for i, flag in ipairs(flags) do quoted[i] = ("%q"):format(flag) end
  -- -fno-exceptions and -std=c11 are for C: some are only warnings there
  local r = script(('build.cc({ sources = { "c/a.c" }, flags = { %s } })\nprint("built")\n'):format(table.concat(quoted,
    ", ")), { ["c/a.c"] = A_C })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "built\n1\n")
end)

-- 4: links where luna writes ------------------------------------------------------------------------------

test("4: a .luna that is a link out of the project is not written through, nor emptied", function()
  local victim = outside({ ["build/important.txt"] = "keep", ["other.txt"] = "keep" })
  local before = snapshot(victim)
  local dir = project({
    ["build.lua"] = 'local build = require("@std.build")\nbuild.module("gen", "return 1")\nbuild.file("a.txt", "x")\n',
    ["src/main.lua"] = 'print(require("gen"))\n',
  })
  assert(fs.symlink(victim, dir .. "/.luna"))
  local r = luna({ "run" }, dir)
  test.eq(snapshot(victim), before, "the directory behind .luna changed:\n" .. r.stdout .. r.stderr)
  test.ok(not fs.exists(victim .. "/build/modules"))
end)

test("4: a .luna/build that is a link is not followed", function()
  local victim = outside({ ["important.txt"] = "keep" })
  local before = snapshot(victim)
  local dir = project({
    ["build.lua"] = 'local build = require("@std.build")\nbuild.module("gen", "return 1")\n',
    ["src/main.lua"] = 'print(require("gen"))\n',
  })
  assert(fs.mkdir(dir .. "/.luna"))
  assert(fs.symlink(victim, dir .. "/.luna/build"))
  luna({ "run" }, dir)
  test.eq(snapshot(victim), before, "the directory behind .luna/build changed")
end)

local INSTALLER = 'local build = require("@std.build")\nlocal fs = require("@std.fs")\n'
  .. 'assert(fs.write(build.out .. "/tool", "from-the-script"))\nbuild.install(build.out .. "/tool", "bin/tool")\n'

local function installer(extra)
  local files = {
    ["Luna.toml"] = '[package]\nname = "x"\nversion = "0.1.0"\n[build]\nentry = false\n' .. (extra or ""),
    ["build.lua"] = INSTALLER,
  }
  return project(files)
end

test("4: a dist that is a link out of the project is not written through", function()
  local victim = outside({ ["keep.txt"] = "keep" })
  local before = snapshot(victim)
  local dir = installer()
  assert(fs.symlink(victim, dir .. "/dist"))
  local r = luna({ "build", "-q" }, dir)
  test.eq(snapshot(victim), before, "build.install wrote through dist:\n" .. r.stdout .. r.stderr)
  test.eq(r.code, 1, r.stdout .. r.stderr)
end)

test("4: an [build] output that is a link, and a parent of the destination that is one", function()
  local victim = outside({ ["keep.txt"] = "keep" })
  local before = snapshot(victim)
  local dir = installer('output = "out"\n')
  assert(fs.symlink(victim, dir .. "/out"))
  local r = luna({ "build", "-q" }, dir)
  test.eq(snapshot(victim), before, "build.install wrote through the output:\n" .. r.stdout .. r.stderr)
  test.eq(r.code, 1, r.stdout .. r.stderr)
  -- a parent: dist/bin is a link
  dir = installer()
  assert(fs.mkdir(dir .. "/dist"))
  assert(fs.symlink(victim, dir .. "/dist/bin"))
  r = luna({ "build", "-q" }, dir)
  test.eq(snapshot(victim), before, "build.install wrote through dist/bin:\n" .. r.stdout .. r.stderr)
  test.eq(r.code, 1, r.stdout .. r.stderr)
  -- the destination itself, a link to a file outside, is replaced, not written through
  dir = installer()
  assert(fs.mkdir(dir .. "/dist/bin", { parents = true }))
  assert(fs.symlink(victim .. "/keep.txt", dir .. "/dist/bin/tool"))
  r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.eq(snapshot(victim), before, "build.install wrote through the destination")
  test.eq(fs.read(dir .. "/dist/bin/tool"), "from-the-script")
end)

test("4: ordinary directories still work", function()
  local dir = installer()
  local r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.eq(fs.read(dir .. "/dist/bin/tool"), "from-the-script")
  r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
end)

-- 5: the prompt shows what was asked, escaped -------------------------------------------------------------

test.describe("on a pseudo-terminal", function()
  local tools = assert(fs.temp_dir())
  local helper = tools .. "/pty_helper"
  assert(process.run({ helpers.LUNA, "cc", "-O2", "-o", helper, "tests/std/tty_data/pty_helper.c" }))
  test.after_all(function() fs.remove(tools, { recursive = true }) end)

  local function on_pty(code, input, args, vars)
    local files = {
      ["build.lua"] = 'local build = require("@std.build")\nlocal fs = require("@std.fs")\nio.write("\\1")\n'
        .. "io.stdout:flush()\n" .. code,
      ["src/main.lua"] = "print('main')\n",
    }
    local project_dir = project(files)
    local cmd = { helper, "100", "30", input, "0", helpers.LUNA, "run" }
    for _, arg in ipairs(args or {}) do cmd[#cmd + 1] = arg end
    local env = { TERM = "xterm", LUNA_LANG = "en", LUNA_CACHE_DIR = helpers.CACHE }
    for name, value in pairs(vars or {}) do env[name] = value end
    local result = assert(process.run(cmd, { cwd = project_dir, clear_env = true, env = env, timeout = 60 }))
    local output, status = result.stdout:match("^(.*)\n%-%-\nstatus=(%S+)\n")
    assert(output, result.stdout)
    return (output:gsub("\r\n", "\n")), status
  end

  test("5: a path with escape sequences is shown escaped in the prompt and the refusal", function()
    local output = on_pty('print(select(2, fs.read("/etc/\\27[31mEVIL\\27[2J\\8hostname")))\n', "n\n")
    test.ok(not output:find("\27[31mEVIL", 1, true), "a raw escape sequence reached the terminal")
    test.ok(not output:find("\27[2J", 1, true), "a raw escape sequence reached the terminal")
    test.ok(output:find("\\x1b[31mEVIL", 1, true), output)
  end)

  test("5: a name with control characters is refused before any prompt", function()
    local output = on_pty('print(pcall(build.env, "A\\27[2K\\27[1Afake"))\nprint(pcall(build.run, "do\\27[2Kcker"))\n',
      "y\ny\n")
    test.ok(not output:find("Allow?", 1, true), output)
    test.ok(not output:find("\27[2K", 1, true), "a raw escape sequence reached the terminal")
  end)
end)

test("5: a name with control characters in build.env and build.run raises", function()
  local r = script([[
print(pcall(build.env, "A\nB"))
print(pcall(build.env, "A\27[2K"))
print(pcall(build.run, "x\27[2K"))
print(pcall(build.run, "x\n"))
]])
  test.eq(r.code, 0, r.stderr)
  local count = 0
  for line in r.stdout:gmatch("false\t[^\n]*control") do count = count + 1 end
  test.eq(count, 4, r.stdout)
  test.ok(not r.stdout:find("\27", 1, true), "the message has a raw escape")
end)

-- 6: __DATE__ and __TIME__ ------------------------------------------------------------------------------

local DATES_C = 'const char *stamp(void) { return __DATE__ " " __TIME__ " " __TIMESTAMP__; }\n'
-- The name of an object is a hash of what was compiled, the stamps included.
local PRINT_OBJECT = 'local objects = build.cc({ sources = { "c/a.c" } })\nprint(objects[1]:match("[^/]*$"))\n'

test("6: __DATE__, __TIME__ and __TIMESTAMP__ do not change the objects from one run to the next", function()
  local vars = { LUNA_CACHE_DIR = cache() }
  -- (the same project: the key holds its root, which the prefix map names)
  local first, dir = script(PRINT_OBJECT, { ["c/a.c"] = DATES_C }, nil, vars)
  test.eq(first.code, 0, first.stderr)
  time.sleep(1.2)
  -- the script is another one (a change of build.lua runs it again), the sources the same
  assert(fs.write(dir .. "/build.lua",
    'local build = require("@std.build")\nlocal fs = require("@std.fs")\n--\n' .. PRINT_OBJECT))
  local second = luna({ "run" }, dir, vars)
  test.eq(second.code, 0, second.stderr)
  test.eq(second.stdout, first.stdout, "the object changed between two runs")
  -- SOURCE_DATE_EPOCH is the date: Jan  2 1970, 00:00:00 (and it is not the default one)
  local check = DATES_C ..
    '_Static_assert(__DATE__[0] == \'J\' && __DATE__[5] == \'2\' && __DATE__[7] == \'1\', "date");\n'
    .. '_Static_assert(__TIME__[0] == \'0\' && __TIME__[1] == \'0\', "time");\n'
  local epoch = script(PRINT_OBJECT, { ["c/a.c"] = check }, nil,
    { LUNA_CACHE_DIR = cache(), SOURCE_DATE_EPOCH = "86400" })
  test.eq(epoch.code, 0, epoch.stderr)
  local default = script(PRINT_OBJECT, { ["c/a.c"] = check }, nil, { LUNA_CACHE_DIR = cache() })
  test.eq(default.code, 1, "the default epoch is Jan  1, not Jan  2")
end)

-- 7: SOURCE_DATE_EPOCH is part of what a run depends on -------------------------------------------------------

test("7: a different SOURCE_DATE_EPOCH runs the script again", function()
  local dir = project({
    ["build.lua"] = 'local build = require("@std.build")\nbuild.warn("ran " .. os.time())\n',
    ["src/main.lua"] = "print(1)\n",
  })
  local function run(epoch)
    return luna({ "run" }, dir, { SOURCE_DATE_EPOCH = epoch }).stderr
  end
  test.ok(run("1000"):find("ran 1000", 1, true))
  test.ok(not run("1000"):find("ran", 1, true), "reused with the same epoch")
  test.ok(run("2000"):find("ran 2000", 1, true), "a changed epoch must run the script again")
  test.ok(run(nil):find("ran 0", 1, true), "an unset epoch is a change too")
end)

-- 8: addresses and order ------------------------------------------------------------------------------------------

test("8: tostring and print show no address, and the same text on every run", function()
  local code = [[
local t, f = {}, function() end
print(t, f)
print(tostring(t), tostring(f), tostring({}), tostring(print))
print(tostring(t) == tostring(t), tostring({}) == tostring({}))
local named = setmetatable({}, { __tostring = function() return "named" end })
print(named, tostring(named))
]]
  local first = script(code)
  local second = script(code)
  test.eq(first.code, 0, first.stderr)
  test.eq(second.stdout, first.stdout, "the addresses differ between runs")
  test.ok(first.stdout:find("named\tnamed\n", 1, true), first.stdout)
  test.ok(first.stdout:find("true\tfalse\n", 1, true), first.stdout)
  test.ok(first.stdout:find("^table: 0x%x+\tfunction: 0x%x+\n"), first.stdout)
end)

-- Suspected ---------------------------------------------------------------------------------------------------------

test("a script reads only the fetch cache entries it fetched", function()
  local c = cache()
  local data = outside({ ["pkg.txt"] = "fetched-bytes" })
  local hash = require("luna.internal").sha256("fetched-bytes")
  -- a first project fetches the file
  local first = script(('print(assert(build.fetch({ url = "file://%s/pkg.txt", sha256 = %q })))\n'):format(data, hash),
    nil, { "--allow-read=" .. data }, { LUNA_CACHE_DIR = c })
  test.eq(first.code, 0, first.stderr)
  test.ok(fs.is_file(c .. "/fetch/" .. hash .. "/data"))
  -- another one reads the cache by hand
  local second = script(([[
print(fs.read(%q))
print(select(3, fs.list(%q)))
print(select(3, fs.glob(%q .. "/*/data")))
print(fs.exists(%q))
]]):format(c .. "/fetch/" .. hash .. "/data", c .. "/fetch", c .. "/fetch", c .. "/fetch/" .. hash),
    nil, nil, { LUNA_CACHE_DIR = c })
  test.eq(second.code, 0, second.stderr)
  test.ok(not second.stdout:find("fetched-bytes", 1, true), "another project's fetch was readable:\n" .. second.stdout)
  -- and the one that fetched it reads it
  local third = script(
    ('local p = assert(build.fetch({ url = "file://%s/pkg.txt", sha256 = %q }))\nprint(fs.read(p))\n')
    :format(data, hash), nil, { "--allow-read=" .. data }, { LUNA_CACHE_DIR = c })
  test.eq(third.stdout, "fetched-bytes\n1\n", third.stderr)
end)

test("a second command that reruns the script does not take away what the first loads late", function()
  local dir = project({
    ["build.lua"] = 'local build = require("@std.build")\nlocal fs = require("@std.fs")\nbuild.input("version.txt")\n'
      .. 'build.module("late", ("return %q"):format(fs.read("version.txt")))\n',
    ["version.txt"] = "one",
    ["src/main.lua"] = [[
local fs = require("@std.fs")
if arg[1] == "hold" then
  io.stdout:setvbuf("no")
  print("ready")
  while not fs.exists(os.getenv("GO")) do require("@std.time").sleep(0.05) end
end
print(require("late"))
]],
  })
  local go = dir .. "/go"
  local holder = assert(process.spawn({ helpers.LUNA, "run", "--", "hold" }, {
    cwd = dir,
    clear_env = true,
    env = { LUNA_LANG = "en", LUNA_CACHE_DIR = helpers.CACHE, GO = go },
    stdin = "null",
    stdout = "pipe",
    stderr = "stdout",
  }))
  local lines = holder:lines()
  test.eq(lines(), "ready")
  assert(fs.write(dir .. "/version.txt", "two"))
  local second = luna({ "run" }, dir)
  test.eq(second.stdout, "two\n", second.stderr)
  assert(fs.write(go, ""))
  local rest = {}
  for line in lines do rest[#rest + 1] = line end
  holder:wait()
  test.eq(rest, { "one" }, "the first command lost its module: " .. table.concat(rest, "|"))
end)
