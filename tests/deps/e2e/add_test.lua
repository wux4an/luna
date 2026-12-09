-- luna add, end to end: git libraries in a `luna init` project, against
-- local servers, with an empty environment.
package.path = "tests/deps/e2e/?.lua;" .. package.path
local fs = require("@std.fs")
local harness = require("harness")
local hosts = require("hosts")
local test = require("@std.test")

-- A test that needs a symbolic link, a file name Windows cannot hold or a POSIX mode is skipped on Windows, by name.
local function posix(name, reason, fn)
  if require("@std.env").os == "windows" then
    test.skip(name .. " (skipped on Windows: " .. reason .. ")", fn)
  else
    test(name, fn)
  end
end

local h, dir, parent
test.before_each(function()
  h = harness.start()
  dir, parent = harness.project(h)
end)
test.after_each(function()
  h.stop()
  fs.remove(parent, { recursive = true })
end)

local function add(...)
  return harness.luna(h, { "add", ... }, { cwd = dir })
end

test("a git library: the highest tag, written as its caret, locked, mirrored", function()
  local r = add("github.com/rxi/json.lua")
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "+ github.com/rxi/json.lua v0.1.2 (json)\n")
  local toml = assert(fs.read(dir .. "/Luna.toml"))
  test.ok(toml:find('\n[dependencies]\n"github.com/rxi/json.lua" = "v0.1.2"\n', 1, true), toml)
  local lock = assert(fs.read(dir .. "/Luna.lock"))
  test.ok(
    lock:find(
      'name = "github.com/rxi/json.lua"\nversion = "v0.1.2"\ncommit = "' .. hosts.commit("rxi/json.lua", "v0.1.2")
      .. '"\ntree = "h1:', 1, true), lock)
  test.ok(lock:find('modules = ["json"]\nrequires = []', 1, true), lock)
  test.eq(fs.read(dir .. "/.luna/deps/github.com%2Frxi%2Fjson.lua/json.lua"),
    harness.spec().repos["rxi/json.lua"].head["json.lua"])
  test.eq(fs.read(dir .. "/.luna/deps/path"),
    ".luna/deps/github.com%2Frxi%2Fjson.lua/?.lua\n.luna/deps/github.com%2Frxi%2Fjson.lua/?/init.lua\n")
end)

test("a second library: written as its caret, locked and mirrored under its own directory", function()
  local r = add("github.com/kikito/inspect.lua")
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "+ github.com/kikito/inspect.lua v3.1.3 (inspect)\n")
  local toml = assert(fs.read(dir .. "/Luna.toml"))
  test.ok(toml:find('"github.com/kikito/inspect.lua" = "v3.1.3"', 1, true), toml)
  local lock = assert(fs.read(dir .. "/Luna.lock"))
  test.ok(lock:find('name = "github.com/kikito/inspect.lua"\nversion = "v3.1.3"\n', 1, true), lock)
  test.eq(fs.read(dir .. "/.luna/deps/github.com%2Fkikito%2Finspect.lua/inspect.lua"), harness.INSPECT_LUA)
end)

test("both together, then the same again: nothing changes, nothing is rewritten", function()
  local r = add("github.com/rxi/json.lua", "github.com/kikito/inspect.lua")
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "+ github.com/kikito/inspect.lua v3.1.3 (inspect)\n+ github.com/rxi/json.lua v0.1.2 (json)\n")
  local before_toml, before_lock = fs.read(dir .. "/Luna.toml"), fs.read(dir .. "/Luna.lock")
  local again = add("github.com/rxi/json.lua", "github.com/kikito/inspect.lua")
  test.eq(again.code, 0, again.stderr)
  test.ok(again.stdout:find("already a dependency", 1, true), again.stdout)
  test.eq({ fs.read(dir .. "/Luna.toml"), fs.read(dir .. "/Luna.lock") }, { before_toml, before_lock })
end)

test("@version sets it, @latest upgrades, @commit pins; the change list says so", function()
  local r = add("github.com/rxi/json.lua@v0.1.0")
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "+ github.com/rxi/json.lua v0.1.2 (json)\n", "a caret: the highest compatible tag")
  local toml = assert(fs.read(dir .. "/Luna.toml"))
  test.ok(toml:find('"github.com/rxi/json.lua" = "v0.1.0"', 1, true), toml)
  -- the host gains a tag; luna add @latest upgrades, a plain build keeps the lock
  h.spec.repos["rxi/json.lua"].versions[#h.spec.repos["rxi/json.lua"].versions + 1] =
  { tag = "v0.1.3", files = { ["json.lua"] = "return { version = 3 }" } }
  r = add("github.com/rxi/json.lua@latest")
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "~ github.com/rxi/json.lua v0.1.2 → v0.1.3\n")
  test.ok(assert(fs.read(dir .. "/Luna.toml")):find('"github.com/rxi/json.lua" = "v0.1.3"', 1, true))
  local commit = hosts.commit("rxi/json.lua", "v0.1.0"):sub(1, 10)
  r = add("github.com/rxi/json.lua@" .. commit)
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "~ github.com/rxi/json.lua v0.1.3 → v0.1.0\n")
  test.ok(assert(fs.read(dir .. "/Luna.toml")):find('{ commit = "' .. commit .. '" }', 1, true))
end)

test("a repository with no semver tags is pinned to the default branch's commit, with a note", function()
  local r = add("github.com/ana/notags")
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("no semver tags", 1, true), r.stdout)
  test.ok(
    r.stdout:find("+ github.com/ana/notags " .. hosts.commit("ana/notags", "HEAD"):sub(1, 12) .. " (notags)", 1, true),
    r.stdout)
  test.ok(assert(fs.read(dir .. "/Luna.toml")):find('{ commit = "' .. hosts.commit("ana/notags", "HEAD") .. '" }', 1,
    true))
end)

test("a bare name is E1201, with the modules a locked package already gives as suggestions", function()
  local r = add("inspect")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1201", 1, true), r.stderr)
  test.eq(fs.exists(dir .. "/Luna.lock"), false)
  r = add("github.com/rxi/json.lua")
  test.eq(r.code, 0, r.stderr)
  r = add("json")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("github.com/rxi/json.lua already gives the module json", 1, true), r.stderr)
end)

test("a name that is not a git repository's path is E1201, on the command line and in Luna.toml", function()
  for _, name in ipairs({ "pkg:inspect", "github.com/a" }) do
    local r = add(name)
    test.eq(r.code, 1, name)
    test.ok(r.stderr:find("E1201", 1, true), r.stderr)
  end
  local toml = assert(fs.read(dir .. "/Luna.toml"))
  assert(fs.write(dir .. "/Luna.toml", toml .. '\n[dependencies]\n"pkg:x" = "1"\n'))
  local r = add("github.com/rxi/json.lua")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1201", 1, true), r.stderr)
  test.eq(fs.exists(dir .. "/Luna.lock"), false)
end)

test("an invalid LUNA_DEPS_TEST_HOSTS entry is E1214 before any network access", function()
  for _, bad in ipairs({ "github.com=https://example.org", "github.com=http://example.org:1", "github.com",
    "github.com=http://127.0.0.1:1@example.org", "=http://127.0.0.1:1" }) do
    local r = harness.luna(h, { "add", "github.com/rxi/json.lua" }, { cwd = dir, vars = { LUNA_DEPS_TEST_HOSTS = bad } })
    test.eq(r.code, 1, bad)
    test.ok(r.stderr:find("E1214", 1, true), bad .. ": " .. r.stderr)
    test.eq(fs.exists(dir .. "/Luna.lock"), false)
  end
end)

local function requests(pattern)
  local count = 0
  for _, line in ipairs(h.log) do
    if line:find(pattern) then count = count + 1 end
  end
  return count
end

test("one command asks a repository's refs once, and a tree in the cache is never downloaded again (D35)", function()
  local r = add("github.com/rxi/json.lua", "github.com/kikito/inspect.lua")
  test.eq(r.code, 0, r.stderr)
  test.eq(requests("/rxi/json.lua/info/refs"), 1, table.concat(h.log, "\n"))
  test.eq(requests("/kikito/inspect.lua/info/refs"), 1, table.concat(h.log, "\n"))
  test.eq(requests("/tar%.gz/"), 2)
  -- another project with the same cache: nothing to download
  local other = harness.project(h, "other")
  local before = #h.log
  r = harness.luna(h, { "add", "github.com/rxi/json.lua", "github.com/kikito/inspect.lua" }, { cwd = other })
  test.eq(r.code, 0, r.stderr)
  test.eq(requests("/tar%.gz/"), 2, "the archives came from the cache")
  test.ok(#h.log > before, "(the refs are still asked)")
  test.eq(fs.read(other .. "/.luna/deps/github.com%2Frxi%2Fjson.lua/json.lua"),
    fs.read(dir .. "/.luna/deps/github.com%2Frxi%2Fjson.lua/json.lua"))
  -- and tidy asks for nothing
  before = #h.log
  test.eq(harness.luna(h, { "tidy" }, { cwd = dir }).code, 0)
  test.eq(#h.log, before)
end)

test("what does not exist is E1210; offline is E1207", function()
  local r = add("github.com/rxi/json.lua@v9.9.9")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1210", 1, true), r.stderr)
  r = add("github.com/nobody/nothing")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1210", 1, true), r.stderr)
  r = harness.luna(h, { "add", "github.com/kikito/inspect.lua" }, { cwd = dir, vars = { LUNA_OFFLINE = "1" } })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1207", 1, true), r.stderr)
  test.eq(fs.exists(dir .. "/Luna.lock"), false, "a failure writes nothing")
  test.ok(not assert(fs.read(dir .. "/Luna.toml")):find("[dependencies]", 1, true))
end)

test("outside a project: E0607, at once", function()
  local r = harness.luna(h, { "add", "github.com/rxi/json.lua" }, { cwd = parent })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E0607", 1, true), r.stderr)
end)

test("a module the project has is E1205; the lock and Luna.toml stay as they were", function()
  assert(fs.write(dir .. "/src/json.lua", "return {}"))
  local r = add("github.com/rxi/json.lua")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1205", 1, true) and r.stderr:find("the project", 1, true), r.stderr)
  test.eq(fs.exists(dir .. "/Luna.lock"), false)
end)

test("init.lua files are laid out as <name>/init.lua", function()
  h.spec.repos["ana/initlib"] = {
    versions = { {
      tag = "v1.0.0",
      files = {
        ["initlib/init.lua"] = "return 'root'",
        ["initlib/other.lua"] = "return 'other'",
        ["deep/init.lua"] = "return 'deep'",
      },
    } },
  }
  local r = add("github.com/ana/initlib")
  test.eq(r.code, 0, r.stderr)
  local base = dir .. "/.luna/deps/github.com%2Fana%2Finitlib"
  test.eq(fs.read(base .. "/initlib/init.lua"), "return 'root'", "a file called init.lua is <name>/init.lua")
  test.eq(fs.read(base .. "/deep/init.lua"), "return 'deep'")
  test.eq(fs.read(base .. "/initlib/other.lua"), "return 'other'")
  assert(fs.write(dir .. "/src/main.lua", 'print(require("initlib.other"), require("initlib"), require("deep"))'))
  r = harness.luna(h, { "run" }, { cwd = dir })
  test.eq({ r.code, r.stdout }, { 0, "other\troot\tdeep\n" }, r.stderr)
end)

posix("a .luna/deps that is a link is never written or emptied: E1211", "no symbolic links there", function()
  local outside = assert(fs.temp_dir())
  assert(fs.write(outside .. "/keep.txt", "mine"))
  assert(fs.mkdir(dir .. "/.luna", { parents = true }))
  assert(fs.symlink(outside, dir .. "/.luna/deps"))
  local r = add("github.com/rxi/json.lua")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1211", 1, true), r.stderr)
  test.eq(fs.read(outside .. "/keep.txt"), "mine")
  test.eq(#assert(fs.list(outside)), 1)
  test.eq(fs.exists(dir .. "/Luna.lock"), false, "nothing was written")
  fs.remove(outside, { recursive = true })
end)

-- the review's findings M1, L1, L2 and the constraint written to Luna.toml
local function library(name, files)
  h.spec.repos["ana/" .. name] = { versions = { { tag = "v1.0.0", files = files } } }
end

posix("a library with a file that is not a module name still adds, and the lock reads back (M1)",
  "Windows file names cannot hold a quote", function()
    library("weird", { ["we ird.lua"] = "return 1", ["ok.lua"] = "return 2", ['q"uote.lua'] = "return 3" })
    local r = add("github.com/ana/weird")
    test.eq(r.code, 0, r.stderr)
    test.ok(fs.read(dir .. "/Luna.lock"):find('modules = ["ok"]', 1, true), fs.read(dir .. "/Luna.lock"))
    assert(fs.write(dir .. "/src/main.lua", 'print(require("ok"))'))
    r = harness.luna(h, { "run" }, { cwd = dir })
    test.eq({ r.code, r.stdout }, { 0, "2\n" }, r.stderr)
    r = harness.luna(h, { "tidy", "--check" }, { cwd = dir })
    test.eq(r.code, 0, r.stdout .. r.stderr)
  end)

test("a library whose dependency is not a git name is E1201, not a crash (L2)", function()
  library("baddep", { ["Luna.toml"] = '[dependencies]\n"-foo" = "v1.0.0"\n', ["src/baddep.lua"] = "return 1" })
  local r = add("github.com/ana/baddep")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1201", 1, true) and r.stderr:find("baddep", 1, true), r.stderr)
  test.ok(not r.stderr:find("assertion", 1, true) and not r.stderr:find("traceback", 1, true), r.stderr)
end)

test("what a dependency's files say never reaches the terminal as a control (L1)", function()
  library("esc", { ["Luna.toml"] = '[dependencies]\n"bad\\u001b[2Jname" = "v1.0.0"\n', ["src/esc.lua"] = "return 1" })
  local r = add("github.com/ana/esc")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1201", 1, true), r.stderr)
  test.ok(not (r.stdout .. r.stderr):find("\27", 1, true), (r.stdout .. r.stderr):gsub("\27", "<ESC>"))
end)

test("a version, commit or requirement with a control character, quote or backslash is E1201 and writes nothing",
  function()
    local toml = fs.read(dir .. "/Luna.toml")
    for _, argument in ipairs({ 'github.com/rxi/json.lua@v1.0\n"x', 'github.com/rxi/json.lua@v1"0', "github.com/rxi/json.lua@\\n",
      'github.com/rxi/json.lua@">= 1', "github.com/rxi/json.lua@3\0271" }) do
      local r = add(argument)
      test.eq(r.code, 1, argument)
      test.ok(r.stderr:find("E1201", 1, true), argument .. r.stderr)
      test.eq(fs.read(dir .. "/Luna.toml"), toml)
      test.eq(fs.exists(dir .. "/Luna.lock"), false)
    end
  end)

test("two lunas adding at once lose nothing: Luna.toml, Luna.lock and the mirror have both (M5)", function()
  local process = require("@std.process")
  for round = 1, 3 do
    local environment = { LUNA_CACHE_DIR = h.cache, LUNA_DEPS_TEST_HOSTS = h.map(), HOME = h.cache }
    local children = {}
    for _, name in ipairs({ "github.com/rxi/json.lua", "github.com/kikito/inspect.lua", "github.com/ana/notags" }) do
      children[#children + 1] = assert(process.spawn({ harness.LUNA, "add", name },
        { cwd = dir, env = environment, clear_env = true }))
    end
    for _, child in ipairs(children) do
      local result = assert(child:wait())
      test.eq(result.code, 0, "round " .. round)
    end
    local toml, lock = fs.read(dir .. "/Luna.toml"), fs.read(dir .. "/Luna.lock")
    for _, name in ipairs({ "github.com/rxi/json.lua", "github.com/kikito/inspect.lua", "github.com/ana/notags" }) do
      test.ok(toml:find(name, 1, true), "round " .. round .. " Luna.toml lacks " .. name .. "\n" .. toml)
      test.ok(lock:find(name, 1, true), "round " .. round .. " Luna.lock lacks " .. name)
    end
    -- (the file stays, D36: what matters is that nobody holds it)
    local guard = require("luna.cmd.deps.guard")
    local wait = guard.WAIT
    guard.WAIT = 1
    test.eq(guard.run(dir, function() return true end), true, "the lock is let go")
    guard.WAIT = wait
    local r = harness.luna(h, { "tidy", "--check" }, { cwd = dir })
    test.ok(r.code == 0 or r.stdout:find("nothing requires", 1, true), r.stdout .. r.stderr)
    -- start over
    fs.remove(dir .. "/Luna.lock")
    fs.remove(dir .. "/.luna", { recursive = true })
    local base = assert(fs.read(dir .. "/Luna.toml")):gsub("\n%[dependencies%].*$", "\n")
    assert(fs.write(dir .. "/Luna.toml", base))
  end
end)

test("several names are fetched side by side, and the result is the same as one by one (D35)", function()
  local spec = harness.spec()
  spec.delay = 0.05
  for _, n in ipairs({ "a", "b", "c" }) do
    spec.repos["ana/" .. n] = { versions = { { tag = "v1.0.0", files = { ["src/" .. n .. ".lua"] = "return '" .. n .. "'" } } } }
  end
  h.stop()
  h = harness.start(spec)
  local r = add("github.com/ana/a", "github.com/ana/b", "github.com/ana/c", "github.com/kikito/inspect.lua",
    "github.com/rxi/json.lua")
  test.eq(r.code, 0, r.stderr)
  test.ok(h.peak() >= 3, "requests overlapped: " .. h.peak())
  test.eq(r.stdout, table.concat({ "+ github.com/ana/a v1.0.0 (a)", "+ github.com/ana/b v1.0.0 (b)",
      "+ github.com/ana/c v1.0.0 (c)", "+ github.com/kikito/inspect.lua v3.1.3 (inspect)",
      "+ github.com/rxi/json.lua v0.1.2 (json)", "" },
    "\n"))
  -- a failure in one of them is the resolver's error, the others stay out of the lock
  fs.remove(dir .. "/Luna.lock")
  r = add("github.com/ana/a", "github.com/nobody/nothing")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1210", 1, true), r.stderr)
end)
