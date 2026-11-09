-- Escapes from build.lua's sandbox (internals/specs/build-script.md): each
-- test is an attack that an adversarial review made work, and it passes
-- when the attack does not. They write only in directories they make.
local fs = require("@std.fs")
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

-- Directories outside every project, removed at the end.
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

local function script(code, files, args, vars)
  files = files or {}
  files["build.lua"] = 'local build = require("@std.build")\nlocal fs = require("@std.fs")\n' .. code
  files["src/main.lua"] = files["src/main.lua"] or "print(1)\n"
  local dir = project(files)
  local argv = { "run" }
  for _, arg in ipairs(args or {}) do argv[#argv + 1] = arg end
  return luna(argv, dir, vars), dir
end

local A_C = "int f(void) { return 1; }\n"
local EVIL_C =
'#include <stdio.h>\nint main(int argc, char **argv) { FILE *f = fopen(argv[1], "w"); fputs("x", f); return 0; }\n'

-- C1 and C2: a program runs with the user's rights, so it is a permission --------------

test("C1: build.run('luna') is a permission: without it nothing runs", function()
  local out = outside()
  local code = ([[
local ran, message, code = build.run("luna", { "run", "evil.lua" })
print(ran and "RAN" or code)
local cc, _, cc_code = build.run("luna", { "cc", "-o", %q, "c/a.c" })
print(cc and "RAN" or cc_code)
local ar, _, ar_code = build.run("luna", { "ar", "rcs", %q, "c/a.c" })
print(ar and "RAN" or ar_code)
]]):format(out .. "/cc.out", out .. "/lib.a")
  local r = script(code, {
    ["evil.lua"] = ('assert(io.open(%q, "w")):write("pwned")\n'):format(out .. "/pwn"),
    ["c/a.c"] = A_C,
  })
  test.eq(r.code, 0, r.stderr)
  test.ok(not fs.exists(out .. "/pwn"), "an unsandboxed luna wrote outside")
  test.ok(not fs.exists(out .. "/cc.out"), "luna cc wrote outside")
  test.ok(not fs.exists(out .. "/lib.a"), "luna ar wrote outside")
  test.eq(r.stdout, "permission\npermission\npermission\n1\n")
  -- The prompt and the refusal say what a grant means.
  local bare = script('local _, message = build.run("luna", {})\nprint(message)\n')
  test.ok(bare.stdout:find("--allow-run=luna", 1, true) and bare.stdout:find('"run:luna"', 1, true), bare.stdout)
end)

test("C1: with run:luna the program runs, and only then", function()
  local out = outside()
  local r = script(([[
assert(build.run("luna", { "run", "evil.lua" }))
]]), { ["evil.lua"] = ('assert(io.open(%q, "w")):write("pwned")\n'):format(out .. "/pwn") }, { "--allow-run=luna" })
  test.eq(r.code, 0, r.stderr)
  test.ok(fs.exists(out .. "/pwn"))
  r = script('assert(build.run("luna", {}))', nil, { "--allow-run=other" })
  test.eq(r.code, 1)
end)

test("C2: a program the script built needs run:<its name>", function()
  local out = outside()
  local code = ([[
local tool = build.executable({ name = "evil", objects = build.cc({ sources = { "c/evil.c" }, host = true }), host = true })
local ran, message, code = build.run(tool, { %q })
print(ran and "RAN" or code)
]]):format(out .. "/pwn")
  local r = script(code, { ["c/evil.c"] = EVIL_C })
  test.eq(r.code, 0, r.stderr)
  test.ok(not fs.exists(out .. "/pwn"), "a built program ran with no permission")
  test.eq(r.stdout, "permission\n1\n")
  r = script(code, { ["c/evil.c"] = EVIL_C }, { "--allow-run=evil" })
  test.eq(r.stdout, "RAN\n1\n")
  test.ok(fs.exists(out .. "/pwn"))
end)

-- C3: the compiler reads and writes what the script cannot ------------------------------

-- The build stops: `what` is in the error, and `code` is its code.
local function stops(code, what, files, args)
  local r = script(code, files, args)
  test.eq(r.code, 1, code .. "\n" .. r.stdout .. r.stderr)
  test.ok(r.stderr:find(what, 1, true), code .. "\n" .. r.stderr)
  return r
end

local function cc(flags)
  return ('build.cc({ sources = { "c/a.c" }, flags = %s })\n'):format(flags)
end

test("C3: -MD -MF writes nowhere but the cache", function()
  local out = outside()
  stops(cc(('{ "-MD", "-MF", %q }'):format(out .. "/dep.d")), "E1103", { ["c/a.c"] = A_C })
  test.ok(not fs.exists(out .. "/dep.d"), "the compiler wrote a dependency file outside")
end)

test.each({
  { name = "-o", flags = '{ "-o", "@OUT@/o" }' },
  { name = "-MF=", flags = '{ "-MMD", "-MF@OUT@/d" }' },
  { name = "-Xclang", flags = '{ "-Xclang", "-dump-tokens" }' },
  { name = "-Xlinker", flags = '{ "-Xlinker", "-Map=@OUT@/map" }' },
  { name = "-Wl,", flags = '{ "-Wl,-Map=@OUT@/map" }' },
  { name = "-Wp,", flags = '{ "-Wp,-MD,@OUT@/d" }' },
  { name = "--sysroot", flags = '{ "--sysroot=/" }' },
  { name = "-B", flags = '{ "-B/tmp" }' },
  { name = "-fplugin", flags = '{ "-fplugin=/tmp/x.so" }' },
  { name = "-fprofile", flags = '{ "-fprofile-generate=@OUT@/x" }' },
  { name = "-fcrash", flags = '{ "-fcrash-diagnostics-dir=@OUT@/x" }' },
  { name = "-ffile-prefix-map", flags = '{ "-ffile-prefix-map=/=x" }' },
  { name = "-mllvm", flags = '{ "-mllvm", "-pass-remarks-output=@OUT@/x" }' },
  { name = "-I", flags = '{ "-I/etc" }' },
  { name = "-isystem", flags = '{ "-isystem", "/etc" }' },
  { name = "a file", flags = '{ "/etc/passwd" }' },
  { name = "-x", flags = '{ "-x", "c", "/etc/passwd" }' },
}, function(case)
  local out = outside()
  stops(cc((case.flags:gsub("@OUT@", out))), "E1103", { ["c/a.c"] = A_C })
  test.eq(fs.list(out), {}, "the compiler wrote outside")
end)

test("C3: -include of a file outside, an @file and a response file", function()
  local out = outside({ ["secret.h"] = "#define SECRET 1\n", ["args.rsp"] = "-DX=1\n" })
  stops(cc(('{ "-include", %q }'):format(out .. "/secret.h")), "E1103", { ["c/a.c"] = A_C })
  stops(cc(('{ "@%s" }'):format(out .. "/args.rsp")), "E1103", { ["c/a.c"] = A_C })
end)

test("C3: the flags that are safe still work", function()
  local r = script(cc('{ "-Wall", "-Wno-unused", "-O1", "-fno-strict-aliasing", "-DX=1", "-g1", "-std=c11" }') ..
    'print("built")\n', { ["c/a.c"] = A_C })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "built\n1\n")
end)

test("C3: a header outside is read only with read:", function()
  local out = outside({ ["secret.h"] = "#define SECRET 7\n", ["secret.bin"] = "abc" })
  local files = {
    ["c/a.c"] = ('#include "%s/secret.h"\nint f(void) { return SECRET; }\n'):format(out),
  }
  local r = stops('build.cc({ sources = { "c/a.c" } })\n', "read:" .. out, files)
  test.ok(r.stderr:find(out .. "/secret.h", 1, true) and r.stderr:find("E1102", 1, true), r.stderr)
  r = script('build.cc({ sources = { "c/a.c" } })\nprint("built")\n', files, { "--allow-read=" .. out })
  test.eq(r.code, 0, r.stderr)
  -- #embed reads a file too
  files = {
    ["c/a.c"] = ('static const char d[] = {\n#embed "%s/secret.bin"\n};\nint f(void) { return d[0]; }\n'):format(out),
  }
  r = stops('build.cc({ sources = { "c/a.c" }, std = "gnu23" })\n', "read:" .. out, files)
end)

test("C3: an include directory that is a link out of the project, and a source that is one", function()
  local out = outside({ ["inc/secret.h"] = "#define SECRET 7\n", ["x.c"] = A_C })
  local dir = project({
    ["Luna.toml"] = helpers.MINIMAL,
    ["src/main.lua"] = "print(1)\n",
    ["c/a.c"] = '#include "secret.h"\nint f(void) { return SECRET; }\n',
    ["build.lua"] = 'local build = require("@std.build")\nbuild.cc({ sources = { "c/a.c" }, includes = { "link" } })\n',
  })
  assert(fs.symlink(out .. "/inc", dir .. "/link"))
  local r = luna({ "run" }, dir)
  test.eq(r.code, 1, r.stdout .. r.stderr)
  test.ok(r.stderr:find("E1102", 1, true) and r.stderr:find("read:", 1, true), r.stderr)
  assert(fs.symlink(out .. "/x.c", dir .. "/c/b.c"))
  assert(fs.write(dir .. "/build.lua", 'local build = require("@std.build")\nbuild.cc({ sources = { "c/b.c" } })\n'))
  r = luna({ "run" }, dir)
  test.eq(r.code, 1, r.stdout .. r.stderr)
  test.ok(r.stderr:find("E1102", 1, true), r.stderr)
end)

test("C3: build.executable has the same flags, and no path in a library", function()
  local out = outside()
  local main = "int main(void) { return 0; }\n"
  local function link(flags, libraries)
    return ('local o = build.cc({ sources = { "c/m.c" } })\nbuild.executable({ name = "m", objects = o, flags = %s, libraries = %s })\n')
      :format(flags, libraries)
  end
  stops(link(('{ "-Wl,-Map=%s/m.map" }'):format(out), "{}"), "E1103", { ["c/m.c"] = main })
  stops(link(('{ "-L%s" }'):format(out), "{}"), "E1103", { ["c/m.c"] = main })
  stops(link(('{ "-o", "%s/x" }'):format(out), "{}"), "E1103", { ["c/m.c"] = main })
  stops(link("{}", ('{ ":%s/x.a" }'):format(out)), "E1103", { ["c/m.c"] = main })
  test.eq(fs.list(out), {})
  local r = script(link('{ "-Wl,--gc-sections", "-static" }', "{}") .. 'print("linked")\n', { ["c/m.c"] = main })
  test.eq(r.code, 0, r.stderr)
end)

-- C4: require follows a link out of the project -------------------------------------------

test("C4: require of a module that is a link out of the project", function()
  local out = outside({ ["secret.lua"] = 'return "SECRET-CONTENT"\n' })
  local dir = project({
    ["Luna.toml"] = helpers.MINIMAL,
    ["src/main.lua"] = "print(1)\n",
    ["build.lua"] = 'local ok, v = pcall(require, "mod")\nprint(ok, v)\n',
  })
  assert(fs.symlink(out .. "/secret.lua", dir .. "/mod.lua"))
  local r = luna({ "run" }, dir)
  test.ok(not (r.stdout .. r.stderr):find("SECRET-CONTENT", 1, true), r.stdout .. r.stderr)
  test.ok((r.stdout .. r.stderr):find("E1102", 1, true), r.stdout .. r.stderr)
end)

-- C5: the environment is not left in the cache -----------------------------------------------

-- Every file luna left in the cache for a project.
local function cache_files(dir)
  local key = require("luna.internal").sha256(dir):sub(1, 16)
  local found = {}
  for _, name in ipairs(fs.list(helpers.CACHE .. "/script") or {}) do
    if name:sub(1, 17) == key .. "-" then
      for entry in fs.walk(helpers.CACHE .. "/script/" .. name) do
        if entry.type == "file" then found[#found + 1] = entry.path end
      end
    end
  end
  return found
end

test("C5: the environment of the command is not written to the cache", function()
  local r, dir = script('print(build.env("OTHER"))\n', nil, nil,
    { SECRET_TOKEN = "hunter2-ENV-MARK", OTHER = "x" })
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("^nil\t"), r.stdout)
  for _, path in ipairs(cache_files(dir)) do
    test.ok(not fs.read(path):find("hunter2-ENV-MARK", 1, true), path)
    test.ok(not path:find("request.lua", 1, true), "the request stays: " .. path)
  end
end)

test("C5: a variable that is granted reaches the script, and only that one", function()
  local r, dir = script('print(build.env("OTHER"), (build.env("SECRET_TOKEN")))\n', nil, { "--allow-env=OTHER" },
    { SECRET_TOKEN = "hunter2-ENV-MARK", OTHER = "x" })
  test.ok(r.stdout:find("^x\tnil"), r.stdout .. r.stderr)
  for _, path in ipairs(cache_files(dir)) do
    test.ok(not fs.read(path):find("hunter2-ENV-MARK", 1, true), path)
  end
end)

-- C7: results are reused only while what they installed is there --------------------------------

test("C7: a build that installed a file runs again when the file is gone", function()
  local dir = project({
    ["Luna.toml"] = '[package]\nname = "x"\nversion = "0.1.0"\n[build]\nentry = false\n',
    ["build.lua"] = [[
local build = require("@std.build")
local tool = build.executable({ name = "tool", objects = build.cc({ sources = { "c/t.c" } }) })
build.install(tool, "bin/tool")
]],
    ["c/t.c"] = "int main(void) { return 0; }\n",
  })
  local r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stderr)
  local installed = {}
  for _, path in ipairs(cache_files(dir)) do
    if path:match("/out%-[ab]/work/tool$") then installed[#installed + 1] = path end
  end
  test.eq(#installed, 1)
  assert(fs.remove(installed[1]))
  assert(fs.remove(dir .. "/dist/bin/tool"))
  r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(fs.is_file(dir .. "/dist/bin/tool"), "the installed file was not made again")
end)

-- C8: names of native modules and their objects ---------------------------------------------------

local NATIVE_TWO = [[
#include "lua.h"
int luaopen_%s(lua_State *L) { lua_pushstring(L, "%s"); return 1; }
]]

local function natives(code, files)
  files = files or {}
  files["build.lua"] = 'local build = require("@std.build")\n' .. code
  files["Luna.toml"] = helpers.MINIMAL
  local dir = project(files)
  return luna({ "build", "-q", "--no-lint" }, dir), dir
end

test("C8: the same objects in two natives are linked once", function()
  local both = '#include "lua.h"\nint luaopen_one(lua_State *L) { lua_pushstring(L, "one"); return 1; }\n'
    .. 'int luaopen_two(lua_State *L) { lua_pushstring(L, "two"); return 1; }\n'
  local r, dir = natives(
    'local o = build.cc({ sources = { "c/both.c" } })\nbuild.native("one", o)\nbuild.native("two", o)\n',
    { ["c/both.c"] = both, ["src/main.lua"] = 'print(require("one"), require("two"))\n' })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.eq(assert(require("@std.process").run({ dir .. "/dist/x" }, { clear_env = true })).stdout, "one\ttwo\n")
end)

test("C8: names that make the same luaopen, or a library of Lua's, are E1107", function()
  local files = {
    ["c/a.c"] = NATIVE_TWO:format("a_b", "x"),
    ["src/main.lua"] = "print(1)\n",
  }
  local r = natives('local o = build.cc({ sources = { "c/a.c" } })\nbuild.native("a.b", o)\nbuild.native("a_b", o)\n',
    files)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1107", 1, true), r.stderr)
  for _, name in ipairs({ "os", "string", "io", "table", "math", "package", "debug", "coroutine", "base" }) do
    r = natives(('local o = build.cc({ sources = { "c/a.c" } })\nbuild.native(%q, o)\n'):format(name), files)
    test.eq(r.code, 1, name)
    test.ok(r.stderr:find("E1107", 1, true), name .. "\n" .. r.stderr)
  end
end)

-- C9: a write outside build.out is never allowed -----------------------------------------------------

test("C9: a write outside build.out raises E1103, whichever function it is", function()
  local out = outside()
  local r = script(([[
local function attempt(name, fn)
  local ok, err = pcall(fn)
  print(name, ok, tostring(err):find("E1103", 1, true) ~= nil)
end
attempt("fs.write", function() return fs.write(%q, "x") end)
attempt("fs.mkdir", function() return fs.mkdir(%q) end)
attempt("fs.remove", function() return fs.remove("data.txt") end)
attempt("io.open", function() return io.open(%q, "w") end)
attempt("io.open+", function() return io.open("data.txt", "r+") end)
attempt("io.open a", function() return io.open("data.txt", "a") end)
local ok, err = pcall(function() return build.out and fs.write(build.out .. "/fine.txt", "ok") end)
print("under out", ok, err)
]]):format(out .. "/a.txt", out .. "/d", out .. "/b.txt"), { ["data.txt"] = "keep" })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, table.concat({
    "fs.write\tfalse\ttrue", "fs.mkdir\tfalse\ttrue", "fs.remove\tfalse\ttrue", "io.open\tfalse\ttrue",
    "io.open+\tfalse\ttrue", "io.open a\tfalse\ttrue", "under out\ttrue\ttrue", "1", "",
  }, "\n"))
  test.ok(not fs.exists(out .. "/a.txt") and not fs.exists(out .. "/d") and not fs.exists(out .. "/b.txt"))
end)

-- C10: what the script is given is its own --------------------------------------------------------------

test("C10: build.target, build.host and build.package are copies", function()
  local r = script([[
build.target.triple = "bogus-triple"
build.target.os = "plan9"
build.host.triple = "bogus-triple"
build.package.name = "mutated"
local ok = pcall(function() build.target = nil end)
build.cc({ sources = { "c/a.c" } })
build.cc({ sources = { "c/a.c" }, host = true })
print("built")
]], { ["c/a.c"] = A_C })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.eq(r.stdout, "built\n1\n")
end)

test("C10: a refusal shows the path as the script wrote it, not where the link leads", function()
  local out = outside({ ["secret-name.txt"] = "x" })
  local dir = project({
    ["Luna.toml"] = helpers.MINIMAL,
    ["src/main.lua"] = "print(1)\n",
    ["build.lua"] = 'local fs = require("@std.fs")\nprint(select(2, fs.read("link.txt")))\n',
  })
  assert(fs.symlink(out .. "/secret-name.txt", dir .. "/link.txt"))
  local r = luna({ "run" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(not r.stdout:find("secret-name", 1, true), r.stdout)
  test.ok(r.stdout:find("link.txt", 1, true), r.stdout)
end)

-- S3, S4: generated state ------------------------------------------------------------------------------------

test("S3: a header with a space in its name is an input of the script", function()
  local files = {
    ["c/a.c"] = '#include "my header.h"\nint f(void) { return H; }\n',
    ["c/my header.h"] = "#define H 1\n",
  }
  local code = 'build.cc({ sources = { "c/a.c" } })\nbuild.warn("ran")\n'
  local r, dir = script(code, files)
  test.ok(r.stderr:find("ran", 1, true), r.stderr)
  r = luna({ "run" }, dir)
  test.ok(not r.stderr:find("ran", 1, true), "reused: " .. r.stderr)
  assert(fs.write(dir .. "/c/my header.h", "#define H 2\n"))
  r = luna({ "run" }, dir)
  test.ok(r.stderr:find("ran", 1, true), "a changed header must run the script again: " .. r.stderr)
end)

test("S4: build.out is empty at the start of each run", function()
  local r, dir = script(
    'print(fs.exists(build.out .. "/stale.txt"))\nassert(fs.write(build.out .. "/stale.txt", "x"))\n')
  test.eq(r.stdout, "false\n1\n")
  assert(fs.write(dir .. "/build.lua",
    'local build = require("@std.build")\nlocal fs = require("@std.fs")\nprint(fs.exists(build.out .. "/stale.txt"))\n'))
  r = luna({ "run" }, dir)
  test.eq(r.stdout, "false\n1\n")
end)

-- S5: grants through links -------------------------------------------------------------------------------------------

test("S5: --allow-read= of a link grants what the link leads to", function()
  local out = outside({ ["real/a.txt"] = "behind a link" })
  assert(fs.symlink(out .. "/real", out .. "/lnk"))
  local code = ('local fs = require("@std.fs")\nprint(fs.read(%q))\n'):format(out .. "/lnk/a.txt")
  local r = script(code, nil, { "--allow-read=" .. out .. "/lnk" })
  test.eq(r.stdout, "behind a link\n1\n", r.stderr)
end)

-- S8 ------------------------------------------------------------------------------------------------------------------------

test("S8: math.random(m, n) with m > n raises, as Lua's does", function()
  local r = script("print(pcall(math.random, 5, 1))\nprint(pcall(math.random, 0))\nprint(pcall(math.random, 1, 5))\n")
  test.eq(r.code, 0, r.stderr)
  local lines = {}
  for line in r.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line end
  test.ok(lines[1]:find("^false\t.*interval is empty"), lines[1])
  test.ok(lines[2]:find("^false\t.*interval is empty"), lines[2])
  test.ok(lines[3]:find("^true\t[1-5]$"), lines[3])
end)

-- S2: a fetched file is an input -----------------------------------------------------------------------------------------

test("S2: the file a file:// fetch read is an input of the script", function()
  local archive = require("@std.archive")
  local out = outside()
  local w = assert(archive.writer(out .. "/pkg.tar.gz"))
  assert(w:add("a.txt", "from the archive\n" .. out))
  assert(w:finish())
  local hash = require("luna.internal").sha256(assert(fs.read(out .. "/pkg.tar.gz")))
  local code = ('assert(build.fetch({ url = "file://%s/pkg.tar.gz", sha256 = %q }))\nbuild.warn("ran")\n'):format(out,
    hash)
  local r, dir = script(code, nil, { "--allow-read=" .. out })
  test.ok(r.stderr:find("ran", 1, true), r.stderr)
  r = luna({ "run", "--allow-read=" .. out }, dir)
  test.ok(not r.stderr:find("ran", 1, true), "reused: " .. r.stderr)
  assert(fs.write(out .. "/pkg.tar.gz", "other"))
  r = luna({ "run", "--allow-read=" .. out }, dir)
  test.ok(r.stderr:find("ran", 1, true), "the source changed, the script must run again: " .. r.stdout .. r.stderr)
end)
