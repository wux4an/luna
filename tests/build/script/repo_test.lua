-- What luna's own build.lua needs of @std.build (internals/specs/repo-build.md,
-- the gaps): installing files of the project without rewriting equal ones and
-- removing the ones a run no longer installs, a source the script wrote,
-- libraries from a directory of the project, and the flags of third-party
-- code. Each allowance has the test that shows it cannot be abused.
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

local NOENTRY = '[package]\nname = "x"\nversion = "0.1.0"\n[build]\nentry = false\n'
local MAIN_C = '#include <stdio.h>\nint main(void) { printf("hi"); return 0; }\n'

local function script(code, files)
  files = files or {}
  files["Luna.toml"] = files["Luna.toml"] or NOENTRY
  files["build.lua"] = 'local build = require("@std.build")\nlocal fs = require("@std.fs")\n' .. code
  return project(files)
end

local function build(dir, ...)
  return luna({ "build", "-q", ... }, dir)
end

-- install ---------------------------------------------------------------------------

test("build.install of project files: not written again when equal, written when changed", function()
  local dir = script('build.install("data/a.txt", "out/a.txt")\nbuild.install("data/b.txt", "out/b.txt")\n',
    { ["data/a.txt"] = "A", ["data/b.txt"] = "B" })
  local r = build(dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(fs.read(dir .. "/dist/out/a.txt"), "A")
  local before = fs.stat(dir .. "/dist/out/a.txt").mtime
  assert(fs.touch(dir .. "/dist/out/a.txt", { mtime = before - 1000 }))
  before = fs.stat(dir .. "/dist/out/a.txt").mtime
  assert(fs.write(dir .. "/data/b.txt", "B2"))
  r = build(dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(fs.read(dir .. "/dist/out/b.txt"), "B2")
  test.eq(fs.stat(dir .. "/dist/out/a.txt").mtime, before) -- equal: left alone
end)

test("build.install removes what an earlier run installed and this one does not, and only that", function()
  local dir = script('build.install("data/a.txt", "out/a.txt")\nbuild.install("data/b.txt", "out/b.txt")\n',
    { ["data/a.txt"] = "A", ["data/b.txt"] = "B" })
  test.eq(build(dir).code, 0)
  -- a file nobody installed, and a destination that became a link
  assert(fs.write(dir .. "/dist/out/mine.txt", "mine"))
  assert(fs.write(dir .. "/secret.txt", "secret"))
  assert(fs.remove(dir .. "/dist/out/b.txt"))
  assert(fs.symlink(dir .. "/secret.txt", dir .. "/dist/out/b.txt"))
  assert(fs.write(dir .. "/build.lua",
    'local build = require("@std.build")\nbuild.install("data/a.txt", "out/a.txt")\n-- one less\n'))
  local r = build(dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(fs.is_file(dir .. "/dist/out/a.txt"))
  test.eq(fs.read(dir .. "/dist/out/mine.txt"), "mine") -- not luna's
  test.eq(fs.read(dir .. "/secret.txt"), "secret")
  test.ok(fs.lstat(dir .. "/dist/out/b.txt"), "a link in the place of a stale file is left alone")
  -- a script cannot ask luna to delete: a run that installs nothing removes only its own earlier files
  assert(fs.write(dir .. "/build.lua", 'local build = require("@std.build")\n-- nothing\n'))
  r = build(dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(not fs.exists(dir .. "/dist/out/a.txt"))
  test.eq(fs.read(dir .. "/dist/out/mine.txt"), "mine")
end)

test("build.install of a project file follows the read rules", function()
  local dir = script('build.install("link.txt", "x")\n', { ["data/a.txt"] = "A" })
  assert(fs.symlink("/etc/hostname", dir .. "/link.txt"))
  local r = build(dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1102", 1, true), r.stderr)
  for _, bad in ipairs({ '"/etc/hostname"', '"../x"', '"data/../../x"', '"data"' }) do
    assert(fs.write(dir .. "/build.lua", ('local build = require("@std.build")\nbuild.install(%s, "x")\n'):format(bad)))
    r = build(dir)
    test.eq(r.code, 1, bad)
    test.ok(r.stderr:find("build.lua:2", 1, true), bad .. r.stderr)
  end
  assert(fs.write(dir .. "/build.lua", 'local build = require("@std.build")\nbuild.install("data/a.txt", "../x")\n'))
  test.eq(build(dir).code, 1) -- destinations stay relative and inside
end)

-- a source the script wrote ------------------------------------------------------------

test("build.cc compiles a source the script wrote in build.out, and only there", function()
  local dir = script([[
assert(fs.write(build.out .. "/gen.c", ]] .. ("%q"):format(MAIN_C) .. [[))
local exe = build.executable({ name = "gen", objects = build.cc({ sources = { build.out .. "/gen.c" } }) })
build.install(exe, "bin/gen")
]])
  local r = build(dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(assert(process.run({ dir .. "/dist/bin/gen" }, { clear_env = true })).stdout, "hi")
  for _, bad in ipairs({ '"/etc/x.c"', 'build.out .. "/../x.c"', '"/tmp/x.c"' }) do
    assert(fs.write(dir .. "/build.lua",
      ('local build = require("@std.build")\nbuild.cc({ sources = { %s } })\n'):format(bad)))
    r = build(dir)
    test.eq(r.code, 1, bad)
    test.ok(r.stderr:find("build.lua:2", 1, true), bad .. r.stderr)
  end
end)

test("an object of a generated source is the same whichever work directory it was written in", function()
  local dir = script([[
assert(fs.write(build.out .. "/gen.c", ]] .. ("%q"):format(MAIN_C) .. [[))
build.cc({ sources = { build.out .. "/gen.c" } })
]])
  test.eq(build(dir).code, 0)
  local function objects()
    local n = 0
    for _, name in ipairs(fs.list(helpers.CACHE .. "/build-cc") or {}) do n = n + 1 end
    return n
  end
  local first = objects()
  assert(fs.write(dir .. "/build.lua", fs.read(dir .. "/build.lua") .. "-- again\n")) -- reruns, the other out dir
  test.eq(build(dir).code, 0)
  assert(fs.write(dir .. "/build.lua", fs.read(dir .. "/build.lua") .. "-- and again\n"))
  test.eq(build(dir).code, 0)
  test.eq(objects(), first)
end)

-- libraries from a directory of the project ---------------------------------------------

local function archive_project(extra)
  local files = {
    ["lib/answer.c"] = "int answer(void) { return 42; }\n",
    ["c/main.c"] = '#include <stdio.h>\nint answer(void);\nint main(void) { printf("%d", answer()); return 0; }\n',
  }
  for path, text in pairs(extra or {}) do files[path] = text end
  return files
end

test("build.executable links an archive found in a libdir of the project", function()
  local dir = script([[
local exe = build.executable({ name = "m", objects = build.cc({ sources = { "c/main.c" } }),
  libdirs = { "lib" }, libraries = { "answer", "libanswer2.a" } })
build.install(exe, "bin/m")
]], archive_project({ ["c/second.c"] = "" }))
  -- the archives are made with luna itself, like gen 0's are made by docker
  for _, step in ipairs({
    { "cc", "--target=" .. ({ amd64 = "x86_64", arm64 = "aarch64", rv64 = "riscv64" })[require("@std.env").arch]
    .. "-unknown-linux-musl", "-c", "lib/answer.c", "-o", "lib/answer.o" },
    { "ar", "rcs", "lib/libanswer.a", "lib/answer.o" },
    { "ar", "rcs", "lib/libanswer2.a" },
  }) do
    test.eq(luna(step, dir).code, 0)
  end
  local r = build(dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(assert(process.run({ dir .. "/dist/bin/m" }, { clear_env = true })).stdout, "42")
end)

test("libdirs and libraries cannot reach outside the project", function()
  local dir = script("-- set below\n", archive_project())
  assert(fs.symlink("/etc", dir .. "/lib/etc"))
  assert(fs.symlink("/etc/hostname", dir .. "/lib/libhost.a"))
  local function try(libdirs, libraries)
    assert(fs.write(dir .. "/build.lua", ([[
local build = require("@std.build")
build.executable({ name = "m", objects = build.cc({ sources = { "c/main.c" } }), libdirs = %s, libraries = %s })
]]):format(libdirs, libraries)))
    return build(dir)
  end
  for _, case in ipairs({
    { '{ "/etc" }', '{ "c" }', "build.lua:2" },
    { '{ ".." }', '{ "c" }', "build.lua:2" },
    { '{ "lib/etc" }', '{ "c" }', "E1102" },
    { '{ "lib" }', '{ "host" }', "E1102" },
    { '{ "lib" }', '{ "../x" }', "E1103" },
    { '{ "lib" }', '{ "/etc/x" }', "E1103" },
  }) do
    local r = try(case[1], case[2])
    test.eq(r.code, 1, case[1] .. case[2])
    test.ok(r.stderr:find(case[3], 1, true), case[1] .. case[2] .. "\n" .. r.stderr)
  end
end)

-- flags of third-party code --------------------------------------------------------------

test("-w, -Wno-… and -static are allowed; what names a file still is not", function()
  local dir = script([[
local objects = build.cc({ sources = { "c/main.c" }, flags = { "-w", "-Wno-parentheses-equality" } })
local exe = build.executable({ name = "m", objects = objects, flags = { "-static" } })
build.install(exe, "bin/m")
]], { ["c/main.c"] = MAIN_C })
  local r = build(dir)
  test.eq(r.code, 0, r.stderr)
  for _, bad in ipairs({ "-Wl,-rpath,/x", "-Wno-x/y", "-fplugin=x", "-o", "-I/etc", "-include", "-Xlinker" }) do
    assert(fs.write(dir .. "/build.lua",
      ('local build = require("@std.build")\nbuild.cc({ sources = { "c/main.c" }, flags = { %q } })\n'):format(bad)))
    r = build(dir)
    test.eq(r.code, 1, bad)
    test.ok(r.stderr:find("E1103", 1, true), bad .. r.stderr)
  end
end)

-- the cache of objects belongs to the compiler's backend, not to the luna file -------------

test("a luna of the same backend finds the objects another one compiled", function()
  local dir = script('build.cc({ sources = { "c/main.c" } })\n', { ["c/main.c"] = MAIN_C })
  test.eq(build(dir).code, 0)
  local function objects()
    return #(fs.list(helpers.CACHE .. "/build-cc") or {})
  end
  local first = objects()
  -- the same executable at another path (and size/mtime) next to the same lib/
  local home = assert(fs.realpath(assert(fs.temp_dir({ prefix = "luna-copy-" }))))
  helpers.created[#helpers.created + 1] = home
  assert(fs.copy(helpers.LUNA, home .. "/luna", { preserve = false }))
  assert(fs.chmod(home .. "/luna", "755"))
  -- (the prefix is the nearest lib/luna up to three levels above the executable)
  local up = assert(fs.realpath(helpers.LUNA)):match("^(.*)/[^/]*$")
  for _ = 1, 4 do
    if fs.is_dir(up .. "/lib/luna") then break end
    up = up:match("^(.*)/[^/]*$")
  end
  assert(fs.symlink(up .. "/lib", home .. "/lib"))
  local r = assert(process.run({ home .. "/luna", "build", "-q" },
    { cwd = dir, clear_env = true, env = { LUNA_LANG = "en", LUNA_CACHE_DIR = helpers.CACHE } }))
  test.eq(r.code, 0, r.stderr)
  test.eq(objects(), first)
end)

-- a member whose name starts like an assembler directive -------------------------------------

test("`.replace = …` (a field) is not `.rep`; a real `.rep` is still refused", function()
  local dir = script('build.cc({ sources = { "c/field.c" } })\n', {
    ["c/field.c"] = "struct s { int replace; int included; };\nstruct s v = { .replace = 1, .included = 2 };\n",
  })
  local r = build(dir)
  test.eq(r.code, 0, r.stderr)
  assert(fs.write(dir .. "/c/field.c", '__asm__(".rep 3\\n nop\\n .endr");\n'))
  r = build(dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1103", 1, true) and r.stderr:find(".rep", 1, true), r.stderr)
end)

test("a source's own includes come before luna's Lua headers", function()
  local dir = script('build.cc({ sources = { "c/main.c" }, includes = { "inc" } })\n', {
    ["inc/lua.h"] = "#define LUA_OWN 1\n",
    ["c/main.c"] = '#include "lua.h"\n#ifndef LUA_OWN\n#error luna\'s lua.h came first\n#endif\nint x;\n',
  })
  local r = build(dir)
  test.eq(r.code, 0, r.stderr)
end)

test("luna test in a project with a build script and no cache directory still runs", function()
  local dir = script("error('must not run')\n", {
    ["Luna.toml"] = '[package]\nname = "x"\nversion = "0.1.0"\n',
    ["a_test.lua"] = 'local test = require("@std.test")\ntest("ok", function() end)\n',
  })
  local r = assert(process.run({ helpers.LUNA, "test" }, { cwd = dir, clear_env = true, env = { LUNA_LANG = "en" } }))
  test.eq(r.code, 0, r.stdout .. r.stderr)
end)
