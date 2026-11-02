-- luna doc after a cross-model review (internals/specs/luna-doc.md): each case
-- is one that went wrong, on a project of its own.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local model = require("luna.cmd.doc.model")
local config = require("luna.cmd.lib.config")

local LUNA = os.getenv("LUNA") or assert(env.executable())

local function luna(cwd, ...)
  return assert(process.run({ LUNA, ... }, {
    cwd = cwd, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

-- A project of `files` in a temporary directory, given to `fn`.
local function with_project(files, fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  if not files["Luna.toml"] then assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n')) end
  for name, text in pairs(files) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

local function model_of(dir)
  return assert(model.build({ project = assert(config.load(dir)) }))
end

test("luna doc fails on a denied lint and on a module that does not compile; the site is written", function()
  local toml = '[package]\nname = "p"\nversion = "0.1.0"\n\n[lint.levels]\nbroken-doc-link = "deny"\n'
  with_project(
    { ["Luna.toml"] = toml, ["src/m.lua"] = "local m = {}\n--- See [`nope`].\nfunction m.f() end\nreturn m\n" },
    function(dir)
      local r = luna(dir, "doc", "-o", "site")
      test.eq(r.code, 1, r.stderr)
      test.ok(fs.is_file(dir .. "/site/m.html"))
    end)
  with_project({ ["src/m.lua"] = "local m = {}\nreturn m\n", ["src/bad.lua"] = "local x = = 1\n" }, function(dir)
    local r = luna(dir, "doc", "-o", "site")
    test.eq(r.code, 1)
    test.ok(r.stderr:find("E0101", 1, true), r.stderr)
  end)
end)

test("guides: a name with .. builds, two files that would share a page get two", function()
  with_project({
    ["src/m.lua"] = "local m = {}\nreturn m\n",
    ["docs/v1..2.md"] = "# Upgrading\n",
    ["docs/a/b.md"] = "# One\n",
    ["docs/a.b.md"] = "# Two\n",
  }, function(dir)
    local r = luna(dir, "doc", "-o", "site")
    test.eq(r.code, 0, r.stderr)
    local one, two = fs.read(dir .. "/site/guide.a.b.html") or "", fs.read(dir .. "/site/guide.a.b-2.html") or ""
    test.ok((one .. two):find("One", 1, true) and (one .. two):find("Two", 1, true), one .. two)
  end)
end)

test("an item's ---@example file and overloads are shown; two items' # Errors have two ids", function()
  local source = table.concat({
    "local m = {}", "",
    "--- Adds.", "---", "--- # Errors", "---@example examples/use.lua", "---@overload fun(a: string): string",
    "---@param a number", "---@return number", "function m.add(a) return a end", "",
    "--- Subtracts.", "---", "--- # Errors", "function m.sub(a) return a end", "", "return m", "",
  }, "\n")
  with_project({ ["src/m.lua"] = source, ["examples/use.lua"] = 'local m = require("m")\nprint(m.add(40))\n' },
    function(dir)
      test.eq(luna(dir, "doc", "-o", "site").code, 0)
      local page = fs.read(dir .. "/site/m.html")
      test.ok(page:find("examples/use.lua", 1, true) and page:find("40", 1, true), "the example file")
      test.ok(page:find("(a: string): string", 1, true), "the overload")
      test.ok(page:find('id="m.add-errors"', 1, true) and page:find('id="m.sub-errors"', 1, true), "two ids")
    end)
end)

test("the model: a nested table keeps no other's docs, a one-line method's docs stay its own, one type per name",
  function()
    with_project({
      ["src/m.lua"] = table.concat({
        "local m = {}", "m.sub = {}", "", "--- Sub function.", "function m.sub.run() end", "",
        "--- Deposit money.", "function m:deposit(n) self.n = (self.n or 0) + n end", "", "return m", "",
      }, "\n"),
      ["src/a.lua"] = "---@class Options\n---@field x integer\nlocal a = {}\nreturn a\n",
      ["src/b.lua"] = "---@class Options\n---@field y integer\nlocal b = {}\nreturn b\n",
    }, function(dir)
      local m = model_of(dir)
      local _, sub = model.find(m, "m.sub")
      test.ok(not sub or sub.doc ~= "Sub function.", "sub keeps no docs of run")
      local _, n = model.find(m, "m.n")
      test.ok(not n or n.doc ~= "Deposit money.", "n keeps no docs of deposit")
      local options = 0
      for _, ty in ipairs(m.types) do
        if ty.name == "Options" then options = options + 1 end
      end
      test.eq(options, 1)
    end)
  end)

test("re-exports are names of the docs; a method's calls are found; empty lists are [] in JSON", function()
  with_project({
    ["src/util.lua"] = "local util = {}\n--- Makes.\nfunction util.make() return 1 end\nreturn util\n",
    ["src/re.lua"] = 'local util = require("util")\nlocal re = {}\nre.make2 = util.make\n--- See [`re.make2`].\n'
      .. "function re.f() end\nreturn re\n",
    ["src/account.lua"] = "local account = {}\naccount.__index = account\n--- New.\n"
      .. "function account.new() return setmetatable({}, account) end\n--- Deposit.\n"
      .. "function account:deposit(n) return n end\nreturn account\n",
    ["examples/use.lua"] = 'local account = require("account")\nlocal acct = account.new()\nacct:deposit(5)\n',
  }, function(dir)
    local m = model_of(dir)
    model.index(m)
    test.ok(model.lookup(m, "re.make2"), "re.make2 is a name")
    local r = luna(dir, "lint", "--format", "short")
    test.ok(not r.stdout:find("L8001", 1, true), r.stdout)
    test.eq(luna(dir, "doc", "-o", "site").code, 0)
    test.ok(fs.read(dir .. "/site/account.html"):find("examples/use.lua:3", 1, true), "found in the code")
    r = luna(dir, "doc", "--format", "json", "-o", "-")
    test.ok(r.stdout:find('"reexports": []', 1, true), "an empty list")
  end)
end)

test("summaries stop at a code block and at a sentence that starts with a digit; a module comment goes past @diagnostic",
  function()
    with_project({
      ["src/m.lua"] = "--- My module.\n---@diagnostic disable: unused-local\nlocal m = {}\n\n--- Describe it.\n"
        .. "--- ```lua\n--- m.f()\n--- ```\nfunction m.f() end\n\n--- Fast. 5x faster.\nfunction m.g() end\n\nreturn m\n",
    }, function(dir)
      local m = model_of(dir)
      local _, mod = model.find(m, "m")
      test.eq(mod.doc, "My module.")
      test.eq(select(2, model.find(m, "m.f")).summary, "Describe it.")
      test.eq(select(2, model.find(m, "m.g")).summary, "Fast.")
    end)
  end)

test("--fix keeps a CRLF file's line ends", function()
  with_project({
    ["src/m.lua"] = "local m = {}\r\n\r\n--- One.\r\n---\r\n--- ```lua\r\n--- m.one() --> 2\r\n--- ```\r\n"
      .. "function m.one() return 1 end\r\n\r\nreturn m\r\n",
  }, function(dir)
    luna(dir, "doc", "--fix")
    local text = fs.read(dir .. "/src/m.lua")
    test.ok(text:find("--- m.one() --> 1\r\n", 1, true), text)
  end)
end)
