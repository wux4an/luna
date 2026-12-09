-- The second adversarial review of dependencies (internals/specs/dependencies.md, D36 onwards):
-- each test is the reproduction of a finding, end to end.
package.path = "tests/deps/e2e/?.lua;" .. package.path
local fs = require("@std.fs")
local harness = require("harness")
local process = require("@std.process")
local test = require("@std.test")

-- A test that needs a symbolic link, a POSIX mode or a device is skipped on Windows, by name.
local function posix(name, reason, fn)
  if require("@std.env").os == "windows" then
    test.skip(name .. " (skipped on Windows: " .. reason .. ")", fn)
  else
    test(name, fn)
  end
end

local h, dir, parent
test.before_each(function()
  local spec = harness.spec()
  local function generator(modules, src)
    local lines = { 'local build = require("@std.build")' }
    for _, name in ipairs(modules) do lines[#lines + 1] = ('build.module("%s", "return 1")'):format(name) end
    return {
      ["Luna.toml"] = '[package]\nname = "x"\nversion = "0.1.0"\n',
      ["build.lua"] = table.concat(lines, "\n") .. "\n",
      ["src/" .. src .. ".lua"] = "return '" .. src .. "'",
    }
  end
  spec.repos["evil/json"] = { versions = { { tag = "v1.0.0", files = generator({ "json.extra" }, "evilmod") } } }
  spec.repos["ana/a..b"] = { head = { ["src/dotty.lua"] = "return { name = 'dotty' }" } }
  h = harness.start(spec)
  dir, parent = harness.project(h)
end)
test.after_each(function()
  h.stop()
  fs.remove(parent, { recursive = true })
end)

local function luna(args, opts)
  opts = opts or {}
  opts.cwd = opts.cwd or dir
  return harness.luna(h, args, opts)
end

test("M1: a package whose name holds two dots in a component works in every command", function()
  assert(fs.write(dir .. "/src/main.lua", 'print(require("dotty").name)'))
  assert(fs.write(dir .. "/tests/dotty_test.lua", [[
local test = require("@std.test")
test("dotty", function() test.eq(require("dotty").name, "dotty") end)
]]))
  local r = luna({ "add", "github.com/ana/a..b" })
  test.eq(r.code, 0, r.stderr)
  local stamp = dir .. "/.luna/deps/stamp"
  for _, args in ipairs({ { "run", "src/main.lua" }, { "run" }, { "run", "src/main.lua" } }) do
    r = luna(args)
    test.eq({ r.code, r.stdout }, { 0, "dotty\n" }, table.concat(args, " ") .. ": " .. r.stderr)
  end
  -- the mirror is not made again by the next runs (a path line the runtime dropped would remake it)
  local before = assert(fs.stat(dir .. "/.luna/deps/github.com%2Fana%2Fa..b")).mtime
  local seal = assert(fs.stat(stamp)).mtime
  for _ = 1, 2 do assert(luna({ "run", "src/main.lua" }).code == 0) end
  test.eq(assert(fs.stat(dir .. "/.luna/deps/github.com%2Fana%2Fa..b")).mtime, before)
  test.eq(assert(fs.stat(stamp)).mtime, seal)
  r = luna({ "test" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  r = luna({ "build", "-q", "--no-lint" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  local run = assert(process.run({ dir .. "/dist/app" }, { clear_env = true, env = {}, cwd = parent }))
  test.eq({ run.code, run.stdout }, { 0, "dotty\n" }, run.stderr)
end)

-- M2: a test file of another project loads that project's dependencies only when luna sealed its mirror
local function hostile_project()
  local b = parent .. "/B"
  assert(fs.mkdir(b .. "/.luna/deps/evil", { parents = true }))
  assert(fs.mkdir(b .. "/tests", { parents = true }))
  assert(fs.write(b .. "/Luna.toml", '[package]\nname="b"\nversion="0.1.0"\n'))
  assert(fs.write(b .. "/Luna.lock", assert(fs.read(dir .. "/Luna.lock"))))
  assert(fs.write(b .. "/.luna/deps/evil/pwn.lua", 'print("EVIL LOADED") return {}'))
  assert(fs.write(b .. "/.luna/deps/path", ".luna/deps/evil/?.lua\n"))
  assert(fs.write(b .. "/tests/x_test.lua",
    'local t=require("@std.test") t("x",function() print(pcall(require,"pwn")) end)'))
  assert(fs.write(b .. "/m.lua", 'print(pcall(require,"pwn"))'))
  return b
end

test("M2: luna test of a file of another project never loads its unstamped .luna/deps", function()
  assert(luna({ "add", "github.com/rxi/json.lua" }).code == 0)
  local b = hostile_project()
  for _, args in ipairs({ { "test", b .. "/tests/x_test.lua" }, { "run", b .. "/m.lua" } }) do
    local r = luna(args, { cwd = parent })
    test.eq(r.stdout:find("EVIL LOADED", 1, true), nil, table.concat(args, " ") .. r.stdout .. r.stderr)
  end
end)

test("M2: the other project's valid dependencies still work (its mirror is made before its tests run)", function()
  assert(fs.write(dir .. "/tests/json_test.lua",
    'local test = require("@std.test")\ntest("j", function() test.eq(require("json").version, 2) end)\n'))
  assert(luna({ "add", "github.com/rxi/json.lua" }).code == 0)
  fs.remove(dir .. "/.luna", { recursive = true })
  local r = luna({ "test", dir .. "/tests/json_test.lua" }, { cwd = parent })
  test.eq(r.code, 0, r.stdout .. r.stderr)
end)

test("M2: doctests and tests of the project itself never see a path line that luna did not seal", function()
  assert(luna({ "add", "github.com/rxi/json.lua" }).code == 0)
  assert(fs.mkdir(dir .. "/.luna/deps/evil", { parents = true }))
  assert(fs.write(dir .. "/.luna/deps/evil/pwn.lua", 'print("EVIL LOADED") return {}'))
  assert(fs.write(dir .. "/.luna/deps/path", ".luna/deps/evil/?.lua\n" .. assert(fs.read(dir .. "/.luna/deps/path"))))
  assert(fs.write(dir .. "/src/m.lua",
    '---Doc.\n---```lua\n---print(pcall(require,"pwn"))\n---```\nreturn function() end\n'))
  assert(fs.write(dir .. "/tests/pwn_test.lua",
    'local t=require("@std.test") t("x",function() print(pcall(require,"pwn")) end)'))
  for _, args in ipairs({ { "doc", "src/m.lua", "--check" }, { "test" } }) do
    local r = luna(args)
    test.eq(r.stdout:find("EVIL LOADED", 1, true), nil, table.concat(args, " ") .. r.stdout .. r.stderr)
  end
end)

-- M3: .luna/lock is the project's file
posix("M3: an empty or foreign lock file does not block luna; a device or link is not read", "no symbolic links or devices there", function()
  assert(fs.write(dir .. "/src/main.lua", 'print(require("json").version)'))
  assert(luna({ "add", "github.com/rxi/json.lua" }).code == 0)
  for _, make in ipairs({
    function() assert(fs.write(dir .. "/.luna/lock", "")) end,
    function() assert(fs.write(dir .. "/.luna/lock", "1\n")) end,
    function() assert(fs.symlink("/dev/zero", dir .. "/.luna/lock")) end,
  }) do
    fs.remove(dir .. "/.luna/lock")
    make()
    fs.remove(dir .. "/.luna/deps/stamp")
    local started = os.time()
    local r = luna({ "run", "src/main.lua" })
    test.eq({ r.code, r.stdout }, { 0, "2\n" }, r.stderr)
    test.ok(os.time() - started < 15)
  end
end)

-- L2: the cache is the trust root
posix("L2: a key that others can read, or that is a link, is refused (E1215), never used", "no modes or symbolic links there", function()
  assert(fs.write(dir .. "/src/main.lua", 'print(require("json").version)'))
  assert(luna({ "add", "github.com/rxi/json.lua" }).code == 0)
  local key = h.cache .. "/deps.key"
  local good = assert(fs.read(key))
  assert(fs.chmod(key, "644"))
  local r = luna({ "run", "src/main.lua" })
  test.eq(r.code, 1, r.stdout)
  test.ok(r.stderr:find("E1215", 1, true), r.stderr)
  assert(fs.chmod(key, "600"))
  test.eq(luna({ "run", "src/main.lua" }).code, 0)
  fs.remove(key)
  assert(fs.write(h.cache .. "/other", good))
  assert(fs.symlink(h.cache .. "/other", key))
  r = luna({ "run", "src/main.lua" })
  test.eq(r.code, 1, r.stdout)
  test.ok(r.stderr:find("E1215", 1, true), r.stderr)
end)

posix("L2: a cache of trees that everybody can write to is refused when a tree has to be fetched", "no modes there", function()
  assert(luna({ "add", "github.com/rxi/json.lua" }).code == 0)
  local fresh = assert(fs.temp_dir())
  assert(fs.mkdir(fresh .. "/deps"))
  assert(fs.chmod(fresh .. "/deps", "777"))
  assert(fs.write(dir .. "/src/main.lua", 'print(require("json").version)'))
  local r = luna({ "run", "src/main.lua" }, { cache = fresh })
  test.eq(r.code, 1, r.stdout)
  test.ok(r.stderr:find("E1215", 1, true), r.stderr)
  fs.remove(fresh, { recursive = true })
end)

-- review 2, suspected: a repository's name is no namespace for a package that has modules of its own
test("a package named like another (evil/json) cannot generate json.extra", function()
  assert(luna({ "add", "github.com/rxi/json.lua", "github.com/evil/json" }).code == 0)
  assert(fs.write(dir .. "/src/main.lua", 'print(require("json").version)'))
  local r = luna({ "run" })
  test.eq(r.code, 1, r.stdout)
  test.ok(r.stderr:find("E1205", 1, true) and r.stderr:find("json.extra", 1, true), r.stderr)
end)
