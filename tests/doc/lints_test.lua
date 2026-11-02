-- luna doc's lints (internals/specs/luna-doc.md, the doc group): the model's
-- (broken-doc-link, private-doc-link) in luna doc and luna lint, the
-- levels of doctest-failed, and `luna doc --annotate` writing the types
-- LuaLS infers. The lints of luna's plugin have their fixtures in
-- tests/lint/codes/ (L8050+).
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local lints = require("luna.cmd.doc.lints")
local model = require("luna.cmd.doc.model")
local config = require("luna.cmd.lib.config")
local levels = require("luna.cmd.lint.levels")

local LUNA = os.getenv("LUNA") or assert(env.executable())

local function luna(cwd, ...)
  return assert(process.run({ LUNA, ... }, {
    cwd = cwd, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

-- A project of `files` in a temporary directory, given to `fn`.
local function with_project(files, fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.write(dir .. "/Luna.toml", files["Luna.toml"] or '[package]\nname = "p"\nversion = "0.1.0"\n'))
  for name, text in pairs(files) do
    if name ~= "Luna.toml" then assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  end
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

local LINKS = table.concat({
  "local m = {}",
  "",
  "--- Links: [`helper`], [`fs.read`], [`std.fs.file`], [`nope`] and [`x`](https://example.com).",
  "function m.run() end",
  "",
  "--- Uses [`m._scan`].",
  "function m.parse() end",
  "",
  "function m._scan() end",
  "",
  "--- Helps.",
  "function m.helper() end",
  "",
  "return m",
  "",
}, "\n")

test("@std's names come from its stubs: modules, their names, types", function()
  for _, name in ipairs({ "fs", "@std.fs", "std.fs", "fs.read", "std.fs.file", "std.fs.file:read", "@std.http.server" }) do
    test.ok(lints.std_has(name), name)
  end
  for _, name in ipairs({ "fs.nope", "nosuch", "nosuch.read" }) do test.ok(not lints.std_has(name), name) end
end)

test("broken and private links: where they are, at their level; @std's names and explicit links are fine", function()
  with_project({ ["src/m.lua"] = LINKS }, function(dir)
    local project = assert(config.load(dir))
    local m = assert(model.build({ project = project }))
    local found = lints.check(m, { root = dir, levels = levels.resolve() })
    local seen = {}
    for _, d in ipairs(found) do seen[#seen + 1] = ("%s %d:%d %s"):format(d.name, d.line, d.column, d.level) end
    test.eq(seen, { "broken-doc-link 3:54 warn", "private-doc-link 6:10 warn" })
    test.eq(found[1].file, dir .. "/src/m.lua")
    test.eq(#lints.check(m, { root = dir, levels = levels.resolve({ doc = "allow" }) }), 0)
  end)
end)

test("luna lint reports them with the rest; luna doc too, and --check fails on a denied one", function()
  with_project({ ["src/m.lua"] = LINKS }, function(dir)
    local r = luna(dir, "lint", "--format", "short")
    test.ok(r.stdout:find("src/m.lua:3:54: warning[L8001]", 1, true), r.stdout)
    test.ok(r.stdout:find("src/m.lua:6:10: warning[L8003]", 1, true), r.stdout)
    r = luna(dir, "lint", "--format", "short", "-A", "broken-doc-link")
    test.ok(not r.stdout:find("L8001", 1, true), r.stdout)
    r = luna(dir, "doc", "-o", dir .. "/site")
    test.eq(r.code, 0, r.stderr)
    test.ok(r.stderr:find("L8001", 1, true), r.stderr)
    r = luna(dir, "doc", "--check")
    test.eq(r.code, 0, r.stderr .. r.stdout)
    assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n\n[lint.levels]\n'
      .. 'broken-doc-link = "deny"\n'))
    r = luna(dir, "doc", "--check")
    test.eq(r.code, 1, r.stderr .. r.stdout)
    test.ok(r.stderr:find("error[L8001]", 1, true), r.stderr)
  end)
end)

test("doctest-failed: allow runs no doctest, warn runs them without failing --check", function()
  local failing =
  "local m = {}\n\n--- One.\n---\n--- ```lua\n--- m.one() --> 2\n--- ```\nfunction m.one() return 1 end\n\nreturn m\n"
  local toml = '[package]\nname = "p"\nversion = "0.1.0"\n\n[lint.levels]\ndoctest-failed = "%s"\n'
  with_project({ ["src/m.lua"] = failing, ["Luna.toml"] = toml:format("allow") }, function(dir)
    local r = luna(dir, "test")
    test.ok(r.stdout:find("no tests found", 1, true), r.stdout)
    test.eq(luna(dir, "doc", "--check").code, 0)
    assert(fs.write(dir .. "/Luna.toml", toml:format("warn")))
    r = luna(dir, "doc", "--check")
    test.eq(r.code, 0)
    test.ok(r.stdout:find("1 failed", 1, true), r.stdout)
    test.eq(luna(dir, "test").code, 1)
  end)
end)

test("--annotate writes the types LuaLS infers above each function, after its docs; never twice", function()
  local source = table.concat({
    "local m = {}",
    "",
    "--- Greets.",
    "function m.greet(name)",
    '  return "Hello, " .. tostring(name)',
    "end",
    "",
    "--- Already annotated.",
    "---@return integer",
    "function m.one() return 1 end",
    "",
    "function m._private() return 1 end",
    "",
    "return m",
    "",
  }, "\n")
  with_project({ ["src/m.lua"] = source }, function(dir)
    local r = luna(dir, "doc", "--annotate")
    test.eq(r.code, 0, r.stderr)
    test.ok(r.stdout:find("1 annotation(s) written in 1 file(s)", 1, true), r.stdout)
    local text = fs.read(dir .. "/src/m.lua")
    test.ok(text:find("--- Greets.\n---@return string\nfunction m.greet(name)", 1, true), text)
    test.ok(text:find("function m._private() return 1 end", 1, true))
    r = luna(dir, "doc", "--annotate")
    test.ok(r.stdout:find("0 annotation(s)", 1, true), r.stdout)
    test.eq(fs.read(dir .. "/src/m.lua"), text)
  end)
end)
