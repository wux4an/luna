-- luna doc's doctests through luna (internals/specs/luna-doc.md, Doctests):
-- `luna test` runs a project's examples (its items, its guides, its
-- `---@example` files) as tests, failures name the comment's line;
-- `luna doc --check` runs only them, and `--fix` rewrites what they expect.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local FIXTURE = "tests/doc/fixtures/doctests"

local function luna(cwd, ...)
  return assert(process.run({ LUNA, ... }, {
    cwd = cwd, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

test("luna test runs the examples: blocks, guides, @example files; failures at the comment's line", function()
  local r = luna(FIXTURE, "test")
  test.eq(r.code, 1, r.stdout)
  local out = r.stdout
  for _, name in ipairs({ "doc: calc (block 1)", "doc: calc.add (block 1)", "doc: calc.div (block 2)",
    "doc: docs/guide.md (block 1)", "doc: calc.pair (examples/pair.lua)" }) do
    test.ok(out:find("✓ " .. name, 1, true), name .. "\n" .. out)
  end
  test.ok(out:find("src/broken.lua:7: expected 2, got 1", 1, true), out)
  test.ok(out:find("src/broken.lua:25: boom", 1, true), out)
  test.ok(out:find("src/broken.lua:14: the example should have raised an error", 1, true), out)
  test.ok(out:find("src/broken.lua:19: expected an error (nope)", 1, true), out)
  test.ok(out:find("11 test(s) in 4 file(s): 7 passed, 4 failed", 1, true), out)
  test.ok(not out:find("calc.div (block 3)", 1, true), "no-run is not run")
  test.ok(not out:find("calc.div (block 4)", 1, true), "ignore is not run")
end)

test("--filter picks doctests by name; test files given by path run alone", function()
  local r = luna(FIXTURE, "test", "--filter", "calc%.div")
  test.eq(r.code, 0, r.stdout)
  test.ok(r.stdout:find("2 test(s) in", 1, true), r.stdout)
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/one_test.lua", 'require("@std.test")("one", function() end)\n'))
  r = luna(FIXTURE, "test", dir .. "/one_test.lua")
  fs.remove(dir, { recursive = true })
  test.eq(r.code, 0, r.stdout)
  test.ok(r.stdout:find("1 test(s) in 1 file(s)", 1, true), r.stdout)
end)

test("luna doc --check runs only the doctests; --fix writes the values the code gives", function()
  local r = luna(FIXTURE, "doc", "--check")
  test.eq(r.code, 1, r.stdout)
  test.ok(r.stdout:find("11 test(s) in 4 file(s)", 1, true), r.stdout)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  for entry in fs.walk(FIXTURE) do
    local target = dir .. "/" .. entry.path:sub(#FIXTURE + 2)
    if entry.type == "dir" then assert(fs.mkdir(target, { parents = true })) end
    if entry.type == "file" then assert(fs.write(target, assert(fs.read(entry.path)))) end
  end
  r = luna(dir, "doc", "--fix")
  local fixed = fs.read(dir .. "/src/broken.lua")
  local calc = fs.read(dir .. "/src/calc.lua")
  fs.remove(dir, { recursive = true })
  test.ok(r.stdout:find("1 example value(s) rewritten", 1, true), r.stdout)
  test.ok(fixed:find("--- broken.one() --> 1\n", 1, true), fixed)
  test.ok(fixed:find("--- broken.one() --> error: nope\n", 1, true), "a --> whose code does not raise stays")
  test.eq(calc, fs.read(FIXTURE .. "/src/calc.lua"))
end)

test("--check outside a project is E0712", function()
  local dir = assert(fs.temp_dir())
  local r = luna(dir, "doc", "--check")
  fs.remove(dir, { recursive = true })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E0712", 1, true), r.stderr)
end)

-- @std's examples are written for POSIX paths, signals and links (`/tmp`, `USR1`, a root of `/`): on Windows their run is
-- the binaries' tests (tests/std, by name in skips.txt), not these.
local std_examples = env.os == "windows" and
  function(name) test.skip(name .. " (skipped on Windows: the examples are POSIX)") end
  or test
std_examples("luna doc @std --check: every example of @std passes", function()
  local r = luna(".", "doc", "@std", "--check")
  test.eq(r.code, 0, r.stdout)
  test.ok(r.stdout:find(" 0 failed", 1, true), r.stdout)
end)

test("an example runs in an empty directory of its own: what it writes never reaches the project", function()
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n'))
  assert(fs.write(dir .. "/src/m.lua",
    'local m = {}\n\n--- Writes.\n---\n--- ```lua\n--- local fs = require("@std.fs")\n'
    ..
    '--- assert(fs.write("out.txt", "x"))\n--- fs.exists("Luna.toml") --> false\n--- ```\nfunction m.f() end\n\nreturn m\n',
    { parents = true }))
  local r = luna(dir, "test")
  local leaked = fs.exists(dir .. "/out.txt")
  fs.remove(dir, { recursive = true })
  test.eq(r.code, 0, r.stdout)
  test.eq(leaked, false)
end)

-- A project of `files` in a temporary directory, given to `fn`.
local function with_project(files, fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n'))
  for name, text in pairs(files) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

test("an @example that is a test file stays a test", function()
  with_project({
    ["src/m.lua"] = "local m = {}\n\n--- One.\n---@example tests/m_test.lua\nfunction m.one() return 1 end\n\nreturn m\n",
    ["tests/m_test.lua"] = 'local test = require("@std.test")\nlocal m = require("m")\n'
      .. 'test("one", function() test.eq(m.one(), 1) end)\n',
  }, function(dir)
    local r = luna(dir, "test")
    test.eq(r.code, 0, r.stdout)
    test.ok(r.stdout:find("✓ one", 1, true), r.stdout)
  end)
end)

test("--fix rewrites every wrong value of a block in one run, print's too", function()
  local source = table.concat({
    "local m = {}", "", "--- One.", "---", "--- ```lua",
    "--- m.one() --> 2", "--- m.one() + 1 --> 3", "--- print(m.one()) --> 5", "--- ```",
    "function m.one() return 1 end", "", "return m", "",
  }, "\n")
  with_project({ ["src/m.lua"] = source }, function(dir)
    local r = luna(dir, "doc", "--fix")
    test.ok(r.stdout:find("3 example value(s) rewritten", 1, true), r.stdout)
    local text = fs.read(dir .. "/src/m.lua")
    test.ok(text:find("--- m.one() --> 1\n--- m.one() + 1 --> 2\n--- print(m.one()) --> 1\n", 1, true), text)
    test.eq(luna(dir, "doc", "--check").code, 0)
  end)
end)

test("no-run blocks are checked, never run: a name nothing defines fails at the comment's line", function()
  local source = table.concat({
    "local m = {}", "",
    "--- Bad.", "---", "--- ```lua no-run", "--- os.exit(m.f(undefined_thing))", "--- ```", "---",
    "--- ```lua no-run", "--- # local conn ---@type any", "--- print(conn)", "--- ```", "---",
    "--- ```lua ignore", "--- this is not Lua", "--- ```",
    "function m.f(x) return x end", "", "return m", "",
  }, "\n")
  with_project({ ["src/m.lua"] = source }, function(dir)
    local r = luna(dir, "doc", "--check")
    test.eq(r.code, 1, r.stderr .. r.stdout)
    test.ok(r.stderr:find("src/m.lua:6:17", 1, true) and r.stderr:find("L1001", 1, true), r.stderr)
    test.ok(not r.stderr:find("conn", 1, true), "a hidden line declares it")
    test.ok(not r.stderr:find("L1000", 1, true), "ignore is not checked")
  end)
end)
