-- Luna.lock: read, write, the same bytes for the same graph, E1203.
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local fs = require("@std.fs")
local test = require("@std.test")
local lock = require("luna.cmd.deps.lock")
local req = require("luna.cmd.deps.req")

local TREE = "h1:" .. ("A"):rep(43) .. "="

local function sample()
  return {
    version = 1,
    packages = {
      ["github.com/kikito/inspect.lua"] = {
        name = "github.com/kikito/inspect.lua",
        version = "v3.1.3",
        commit = ("c"):rep(40),
        tree = TREE,
        modules = { "inspect" },
        requires = {},
      },
      ["github.com/rxi/json.lua"] = {
        name = "github.com/rxi/json.lua",
        version = "v0.1.2",
        commit = ("d"):rep(40),
        tree = TREE,
        modules = { "json", "json.util" },
        requires = { { name = "github.com/kikito/inspect.lua", requirement = assert(req.parse("v3.0.0")) } },
      },
    },
  }
end

local function temp()
  local dir = assert(fs.temp_dir())
  return dir
end

test("a lock is sorted, with a header, and the same for the same packages", function()
  local text = lock.encode(sample())
  test.eq(text, lock.encode(sample()))
  test.ok(text:find("^# Written by luna %(luna add, luna tidy%)%. Do not edit%.\nversion = 1\n"), text)
  local json = text:find('name = "github.com/rxi/json.lua"', 1, true)
  local inspect = text:find('name = "github.com/kikito/inspect.lua"', 1, true)
  test.ok(inspect < json, "sorted by name")
  test.ok(text:find('requires = ["github.com/kikito/inspect.lua v3.0.0"]', 1, true), text)
  test.ok(text:find('modules = ["json", "json.util"]', 1, true), text)
end)

test("what is written is what is read", function()
  local dir = temp()
  test.eq(assert(lock.write(dir, sample())), true)
  test.eq((lock.write(dir, sample())), false, "nothing changed, nothing written")
  local read = assert(lock.read(dir))
  test.eq(read.exists, true)
  local json = read.packages["github.com/rxi/json.lua"]
  test.eq({ json.version, json.commit, json.modules }, { "v0.1.2", ("d"):rep(40), { "json", "json.util" } })
  test.eq(json.requires[1].name, "github.com/kikito/inspect.lua")
  test.ok(req.satisfied(json.requires[1].requirement, { version = "v3.1.3" }))
  test.eq(lock.encode(read), lock.encode(sample()), "a round trip keeps the bytes")
  fs.remove(dir, { recursive = true })
end)

test("a commit requirement survives the round trip", function()
  local value = sample()
  value.packages["github.com/kikito/inspect.lua"].requires = {}
  value.packages["github.com/rxi/json.lua"].requires = {}
  value.packages["github.com/a/b"] = {
    name = "github.com/a/b",
    version = "4f1c0de2aaaa",
    commit = ("e"):rep(40),
    tree = TREE,
    modules = {},
    requires = { { name = "github.com/c/d", requirement = assert(req.parse({ commit = "4f1c0de2" })) } },
  }
  local read = assert(lock.decode(lock.encode(value)))
  test.eq(read.packages["github.com/a/b"].requires[1].requirement.commit, "4f1c0de2")
end)

test("no file is an empty lock", function()
  local dir = temp()
  local read = assert(lock.read(dir))
  test.eq({ read.exists, read.packages }, { false, {} })
  fs.remove(dir, { recursive = true })
end)

test("a lock that does not parse, or is not understood, is E1203", function()
  local good = lock.encode(sample())
  local cases = {
    "version = 1\n[[package\n",
    good:gsub("version = 1", "version = 2", 1),
    good:gsub("\n%[%[package%]%]", "\nextra = 1\n[[package]]", 1),
    good:gsub('tree = "h1:[^"]*"', 'tree = "sha256:abc"', 1),
    good:gsub('commit = "d+"', 'commit = "xyz"', 1),
    good:gsub("modules = %[[^\n]*%]", "modules = 4", 1),
    good:gsub('name = "github.com/kikito/inspect.lua"', 'name = "inspect"', 1),
    good:gsub('commit = "c+"\n', "", 1),
    good:gsub("\ntree", '\nsource = "https://example.org/x"\ntree', 1),
    good:gsub("\nmodules", '\nnative = ["json"]\nmodules', 1),
    good:gsub("requires = %[[^\n]*%]", 'requires = ["x"]', 1),
    good .. "\n[[package]]\n" .. good:match("name = .-\n\n?", 1),
  }
  for i, text in ipairs(cases) do
    local value, message, code = lock.decode(text)
    test.eq({ value, code }, { nil, "E1203" }, ("case %d: %s"):format(i, tostring(message)))
  end
  local _, message = lock.decode("version = 9\n")
  test.ok(message:find("Luna.lock", 1, true), message)
end)

test("a tampered lock: a version with a space or a control character is refused, and so is a module name that is a path",
  function()
    local good = lock.encode(sample())
    for _, bad in ipairs({ 'version = "a b"', 'version = "x\\ny"', 'version = ""' }) do
      local _, _, code = lock.decode((good:gsub('version = "v3.1.3"', bad, 1)))
      test.eq(code, "E1203", bad)
    end
    local _, message, code = lock.decode((good:gsub('modules = %["inspect"%]', 'modules = ["a/b"]', 1)))
    test.eq(code, "E1203")
    -- a name with a bad character says the rule, not that the list is not strings
    test.ok(message:find("letters, digits", 1, true) and not message:find("array of strings", 1, true), message)
    test.ok(message:find("a/b", 1, true), message)
    local _, wrong = lock.decode((good:gsub('modules = %["inspect"%]', "modules = 4", 1)))
    test.ok(wrong:find("array of strings", 1, true), wrong)
  end)

test("a graph becomes a lock", function()
  local graph = {
    packages = {
      ["github.com/a/b"] = {
        name = "github.com/a/b",
        commit = ("e"):rep(40),
        requires = {},
      },
    },
    order = { "github.com/a/b" },
  }
  local value = lock.from_graph(graph, { ["github.com/a/b"] = { tree = TREE, modules = { "b" } } })
  test.eq(value.packages["github.com/a/b"].version, ("e"):rep(12), "no tag: the short commit")
end)

test("a lock luna would refuse to read is never written (review finding M1)", function()
  local dir = temp()
  local value = sample()
  value.packages["github.com/kikito/inspect.lua"].modules = { "we ird" }
  local before = fs.read(dir .. "/Luna.lock")
  local changed, message, code = lock.write(dir, value)
  test.eq({ changed, code }, { nil, "E1203" }, message)
  test.eq(fs.read(dir .. "/Luna.lock"), before)
  fs.remove(dir, { recursive = true })
end)
