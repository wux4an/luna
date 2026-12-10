-- The adversarial review of luna lint (2026-10-20): each case it found,
-- kept as a regression test (internals/specs/luna-lint.md).
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

-- Windows has no symbolic links, FIFOs or POSIX modes in @std.fs (internals/specs/release-pipeline.md, phase 5b, stage 3):
-- a test that needs one is skipped there, with the reason in its name.
local function posix(name, reason, fn)
  if require("@std.env").os == "windows" then
    test.skip(name .. " (skipped on Windows: " .. reason .. ")", fn)
  else
    test(name, fn)
  end
end

local LUNA = os.getenv("LUNA") or assert(require("@std.env").executable())
local CACHE = os.getenv("LUNA_CACHE_DIR")

local function luna(dir, args, env)
  local cmd = { LUNA }
  for _, a in ipairs(args) do cmd[#cmd + 1] = a end
  local vars = { LUNA_CACHE_DIR = CACHE }
  for k, v in pairs(env or {}) do vars[k] = v end
  return assert(process.run(cmd, { cwd = dir, env = vars, clear_env = true, timeout = 300 }))
end

-- A directory with `files` ({path = text}), made fresh.
local function tree(files)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  for name, text in pairs(files) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  return dir
end

local PROJECT = '[package]\nname = "p"\nversion = "0.1.0"\n\n[build]\nentry = "src/main.lua"\n'
local BAD = 'local fs = require("@std.fs")\nfs.raed("x")\n'

test("a project with its entry in src/: @std's types reach src/, src/lib/ and tests/", function()
  local dir = tree({
    ["Luna.toml"] = PROJECT,
    ["src/main.lua"] = 'require("helper")\n',
    ["src/lib/helper.lua"] = BAD,
    ["tests/x_test.lua"] = BAD,
  })
  local r = luna(dir, { "lint", "--format", "short" })
  test.ok(r.stdout:find("src/lib/helper.lua:2:4: error[L1002]", 1, true), r.stdout)
  test.ok(r.stdout:find("tests/x_test.lua:2:4: error[L1002]", 1, true), r.stdout)
  -- After a failure the linter has 10 seconds (middleware.lua): on a cold cache a slow machine may not make it and the
  -- explanation is then left out, by design. The test is about what the explanation finds, so the report of the failing
  -- file is cached first, as tests/lint/middleware_test.lua does, and no deadline decides what it sees.
  luna(dir, { "lint", "src/lib/helper.lua" })
  r = luna(dir, { "run" })
  test.ok(r.stderr:find("found by the linter: L1002", 1, true), r.stderr)
  fs.remove(dir, { recursive = true })
end)

test("columns: multibyte and invalid UTF-8 never crash; carets under the right text", function()
  local dir = tree({ ["a.lua"] = 'local s = "ñññ😀\255" local unused = 1 print(s)\nprint("¡señor!") prnt("x")\n' })
  local r = luna(dir, { "lint", "a.lua" })
  test.eq(r.code, 1, r.stderr)
  test.ok(r.stdout:find('print("¡señor!") prnt("x")\n   |                  ^^^^', 1, true), r.stdout)
  r = luna(dir, { "build", "-q", "a.lua" })
  test.ok(r.stderr:find("error[E0412]", 1, true), r.stderr)
  fs.remove(dir, { recursive = true })
end)

test("syntax errors are L1000 (deny), with their code", function()
  local dir = tree({ ["a.lua"] = "if x then\n" })
  local r = luna(dir, { "lint", "--format", "short", "a.lua" })
  test.eq(r.code, 1)
  test.ok(r.stdout:find("error[L1000]", 1, true), r.stdout)
  test.ok(luna(dir, { "--explain", "parse-error" }).stdout:find("L1000", 1, true))
  fs.remove(dir, { recursive = true })
end)

posix("the cache: a .gitignore changes nothing; a linked file's change is seen", "symbolic links", function()
  local ext = tree({ ["x.lua"] = "print(1)\n" })
  local dir = tree({ ["b.lua"] = "prnt(1)\n" })
  assert(fs.symlink(ext .. "/x.lua", dir .. "/x.lua"))
  local cache = assert(fs.temp_dir())
  local env = { LUNA_CACHE_DIR = cache }
  test.ok(luna(dir, { "lint", "--format", "short", "." }, env).stdout:find("b.lua:1:1", 1, true))
  assert(fs.write(dir .. "/.gitignore", "b.lua\n"))
  test.ok(luna(dir, { "lint", "--format", "short", "." }, env).stdout:find("b.lua:1:1", 1, true))
  assert(fs.write(ext .. "/x.lua", "prnt(2)\n"))
  test.ok(luna(dir, { "lint", "--format", "short", "." }, env).stdout:find("x.lua:1:1", 1, true))
  for _, d in ipairs({ ext, dir, cache }) do fs.remove(d, { recursive = true }) end
end)

posix("a cache directory behind a link, and a malformed cached report", "symbolic links", function()
  local real = assert(fs.temp_dir())
  local link = real .. "-link"
  assert(fs.symlink(real, link))
  local dir = tree({ ["a.lua"] = "prnt(1)\n" })
  local r = luna(dir, { "lint", "--format", "short", "a.lua" }, { LUNA_CACHE_DIR = link })
  test.ok(r.stdout:find("a.lua:1:1: error[L1001]", 1, true), r.stdout)
  for _, report in ipairs(assert(fs.glob(real .. "/luals/lint-*.json"))) do
    assert(fs.write(report, '{"file:///x": 5}'))
  end
  r = luna(dir, { "lint", "--format", "short", "a.lua" }, { LUNA_CACHE_DIR = link })
  test.ok(r.stdout:find("a.lua:1:1: error[L1001]", 1, true), r.stdout)
  fs.remove(link)
  fs.remove(real, { recursive = true })
  fs.remove(dir, { recursive = true })
end)

test("[lint] exclude holds for a file's modules and for luna build; build/ below the top is linted", function()
  local dir = tree({
    ["Luna.toml"] = PROJECT .. '\n[lint]\nexclude = ["src/vendor"]\n',
    ["src/main.lua"] = 'local lib = require("vendor.lib")\nprint(lib)\n',
    ["src/vendor/lib.lua"] = "prnt(1)\n",
    ["src/build/step.lua"] = "prnt(2)\n",
  })
  local r = luna(dir, { "lint", "--format", "short" })
  test.ok(not r.stdout:find("vendor", 1, true), r.stdout)
  test.ok(r.stdout:find("src/build/step.lua:1:1", 1, true), r.stdout)
  test.eq(luna(dir, { "build", "-q", "-o", "app" }).code, 0)
  fs.remove(dir, { recursive = true })
end)

test("a module that does not load: its own error, at its place", function()
  local dir = tree({ ["main.lua"] = 'require("bad")\n', ["bad.lua"] = "local x = = 1\n" })
  local r = luna(dir, { "run", "--no-lint", "main.lua" })
  test.ok(r.stderr:find("error[E0101]: unexpected symbol near '='\n  --> bad.lua:1", 1, true), r.stderr)
  fs.remove(dir, { recursive = true })
end)

test("an error line that is not UTF-8 keeps its code", function()
  local dir = tree({ ["a.lua"] = 'local s = "\255\254 bad"; local t = nil; print(s, t.x)\n' })
  local r = luna(dir, { "run", "--no-lint", "a.lua" })
  test.ok(r.stderr:find("error[E0203]", 1, true), r.stderr)
  fs.remove(dir, { recursive = true })
end)

posix("--fix through a link changes the target, the link stays", "symbolic links", function()
  local ext = tree({ ["x.lua"] = "local x = nil\nprint(x)\n" })
  local dir = tree({})
  assert(fs.symlink(ext .. "/x.lua", dir .. "/x.lua"))
  luna(dir, { "lint", "--fix", "." })
  test.eq(assert(fs.lstat(dir .. "/x.lua")).type, "link")
  test.eq(fs.read(ext .. "/x.lua"), "local x\nprint(x)\n")
  fs.remove(ext, { recursive = true })
  fs.remove(dir, { recursive = true })
end)

test("--fix never shadows a name, and leaves table.insert alone", function()
  local source = "local _x = 5\nlocal x = 1\nprint(_x)\nlocal t = {}\ntable.insert(t, 1)\nprint(t)\n"
  local dir = tree({ ["a.lua"] = source })
  luna(dir, { "lint", "--fix", "a.lua" })
  test.eq(fs.read(dir .. "/a.lua"), source)
  fs.remove(dir, { recursive = true })
end)

test("luna run --no-lint never reaches the program's environment", function()
  local dir = tree({ ["a.lua"] = 'print(os.getenv("LUNA_LINT"))\n' })
  test.eq(luna(dir, { "run", "--no-lint", "a.lua" }).stdout, "nil\n")
  fs.remove(dir, { recursive = true })
end)
