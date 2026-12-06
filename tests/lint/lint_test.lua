-- `luna lint` (internals/specs/luna-lint.md): LuaLS's checks with luna's codes
-- and levels, Luna.toml's [lint], the flags, the output formats.
local fs = require("@std.fs")
local json = require("@std.json")
local process = require("@std.process")
local test = require("@std.test")
local codes = require("luna.cmd.diagnostics.codes")

local LUNA = os.getenv("LUNA") or assert(require("@std.env").executable())
-- A copy outside the repository: its root has a Luna.toml, which a fixture without
-- one of its own would find (and its [lint] exclude names the fixtures).
local TEMP = assert(fs.temp_dir({ prefix = "luna-lint-" }))
for _, name in ipairs({ "fixtures", "codes", "fix" }) do
  assert(fs.copy("tests/lint/" .. name, TEMP .. "/" .. name, { recursive = true }))
end
local FIXTURES = TEMP .. "/fixtures"
test.after_all(function() fs.remove(TEMP, { recursive = true }) end)

local function lint(dir, args)
  local cmd = { LUNA, "lint" }
  for _, a in ipairs(args or {}) do cmd[#cmd + 1] = a end
  -- Outside a project luna lint needs paths: the fixtures without a Luna.toml name ".".
  if not fs.exists(FIXTURES .. "/" .. dir .. "/Luna.toml") then cmd[#cmd + 1] = "." end
  -- (English, whatever the language of the shell that runs the tests)
  return assert(process.run(cmd, { cwd = FIXTURES .. "/" .. dir, env = { LUNA_LANG = "en" }, timeout = 120 }))
end

test("codes, levels and exit code; ---@diagnostic silences one line", function()
  local r = lint("basic", { "--format", "short" })
  test.eq(r.code, 1)
  test.eq(r.stdout, table.concat({
    "main.lua:2:7: warning[L3001]: Unused local `unused`.",
    "main.lua:3:10: error[L1002]: Undefined field `raed`.",
    "main.lua:4:1: error[L1001]: Undefined global `prnt`.",
    "luna lint: 2 error(s), 1 warning(s) in 1 file(s)",
    "",
  }, "\n"))
end)

test("rustc's layout with the lint's name, group and explain", function()
  local r = lint("basic")
  test.ok(r.stdout:find("error[L1002]: Undefined field `raed`.\n  --> main.lua:3:10\n", 1, true), r.stdout)
  test.ok(r.stdout:find("= note: `undefined-field` (correctness): `luna --explain L1002`", 1, true), r.stdout)
end)

test("JSON lines", function()
  local r = lint("basic", { "--format", "json" })
  local first = json.decode(r.stdout:match("^[^\n]+"))
  test.eq({ first.file, first.line, first.code, first.name, first.level },
    { "main.lua", 2, "L3001", "unused-local", "warning" })
end)

test("flags: -A by code, -D warnings", function()
  local r = lint("basic", { "--format", "short", "-A", "L3001", "-A", "undefined-field" })
  test.eq(r.stdout,
    "main.lua:4:1: error[L1001]: Undefined global `prnt`.\nluna lint: 1 error(s), 0 warning(s) in 1 file(s)\n")
  r = lint("basic", { "--format", "short", "-D", "warnings", "-A", "correctness" })
  test.eq({ r.code, r.stdout }, { 1, "main.lua:2:7: error[L3001]: Unused local `unused`.\n"
  .. "luna lint: 1 error(s), 0 warning(s) in 1 file(s)\n" })
  r = lint("basic", { "-W", "unused-locals" })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("unused-local", 1, true), r.stderr)
end)

test("a project: [lint] levels, globals, exclude, modules from the entry's directory", function()
  local r = lint("project", { "--format", "short" })
  test.eq({ r.code, r.stdout }, { 0, "src/main.lua:4:1: warning[L1001]: Undefined global `missing`.\n"
  .. "luna lint: 0 error(s), 1 warning(s) in 1 file(s)\n" })
end)

test("outside a project: without paths it fails at once (E0612); with paths it works", function()
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.write(dir .. "/a.lua", "print(1)\n"))
  local function run(args)
    local cmd = { LUNA, "lint" }
    for _, a in ipairs(args) do cmd[#cmd + 1] = a end
    return assert(process.run(cmd, {
      cwd = dir,
      env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") },
      clear_env = true,
      timeout = 120,
    }))
  end
  local r = run({})
  test.eq({ r.code, r.stdout }, { 1, "" })
  test.ok(r.stderr:find("error[E0612]: no Luna.toml here or above", 1, true), r.stderr)
  r = run({ "--list" })
  test.eq(r.code, 0)
  r = run({ "a.lua" })
  test.eq({ r.code, r.stdout }, { 0, "luna lint: 0 error(s), 0 warning(s) in 0 file(s)\n" })
  r = run({ "." })
  test.eq(r.code, 0, r.stderr)
  fs.remove(dir, { recursive = true })
end)

test("a clean program", function()
  local r = lint("clean")
  test.eq({ r.code, r.stdout }, { 0, "luna lint: 0 error(s), 0 warning(s) in 0 file(s)\n" })
end)

test("--list: every lint with its group and level", function()
  local r = lint("clean", { "--list" })
  local count = 0
  for _, entry in ipairs(codes.all()) do
    if entry.kind == "lint" and not entry.retired then
      count = count + 1
      test.ok(r.stdout:find(entry.code .. "  " .. entry.name, 1, true), entry.code)
    elseif entry.retired then
      test.ok(not r.stdout:find(entry.code, 1, true), entry.code .. " is retired")
    end
  end
  test.ok(count >= 63, count)
end)

-- tests/lint/codes/<code>.lua: luna's lint <code> fires exactly on the
-- lines marked `--! <code>` (the others are cases it must leave alone).
test("luna's own lints: each fires where marked, and only there", function()
  local dir = TEMP .. "/codes"
  -- (`-W doc`: luna doc's lints are allow by default.)
  local r = assert(process.run({ LUNA, "lint", "-W", "doc", "--format", "json", "." },
    { cwd = dir, env = { LUNA_LANG = "en" }, timeout = 120 }))
  local found = {}
  for line in r.stdout:gmatch("[^\n]+") do
    local d = json.decode(line)
    local code = d.file:match("(L%d+)%.lua$")
    if code and d.code == code then
      found[code] = found[code] or {}
      found[code][#found[code] + 1] = d.line
    end
  end
  local count = 0
  for _, entry in ipairs(codes.all()) do
    if entry.kind == "lint" and tonumber(entry.code:sub(3)) >= 50 then
      count = count + 1
      local text = fs.read(dir .. "/" .. entry.code .. ".lua")
      test.ok(text, entry.code .. " has no fixture")
      local marked, n = {}, 0
      for source in (text or ""):gmatch("([^\n]*)\n") do
        n = n + 1
        if source:find("--! " .. entry.code, 1, true) then marked[#marked + 1] = n end
      end
      test.ok(#marked > 0, entry.code)
      test.eq(found[entry.code] or {}, marked, entry.code)
    end
  end
  test.eq(count, 22)
end)

test("a ---@diagnostic comment silences luna's lints by name, without unknown-diag-code", function()
  local dir = TEMP .. "/codes"
  local r = assert(process.run({ LUNA, "lint", "--format", "short", "L2053.lua" },
    { cwd = dir, env = { LUNA_LANG = "en" }, timeout = 120 }))
  test.ok(not r.stdout:find("L2053.lua:8:", 1, true), r.stdout)
  test.ok(not r.stdout:find("L7009", 1, true), r.stdout)
end)

-- The cache (luna.cmd.lib.luals): a report planted in it is what a second
-- run prints, so that run started no LuaLS; a changed file runs it again.
test("unchanged files: the cached report, no LuaLS; a changed file: a new check", function()
  local dir, cache = assert(fs.temp_dir()), assert(fs.temp_dir())
  assert(fs.write(dir .. "/main.lua", 'prnt("y")\n'))
  local function run()
    return assert(process.run({ LUNA, "lint", "--format", "short", "." },
      { cwd = dir, env = { LUNA_CACHE_DIR = cache, LUNA_LANG = "en" }, timeout = 120 })).stdout
  end
  test.ok(run():find("Undefined global `prnt`", 1, true))
  local reports = assert(fs.glob(cache .. "/luals/lint-*.json"))
  test.eq(#reports, 1)
  assert(fs.write(reports[1], (assert(fs.read(reports[1])):gsub("Undefined global", "Planted global"))))
  test.ok(run():find("Planted global `prnt`", 1, true))
  assert(fs.write(dir .. "/main.lua", 'prnt("z")\n'))
  test.ok(run():find("Undefined global `prnt`", 1, true))
  fs.remove(dir, { recursive = true })
  fs.remove(cache, { recursive = true })
end)

-- tests/lint/fix/<code>.lua becomes <code>.fixed.lua with --fix (the
-- cases a fix must leave alone are there too); a second --fix finds
-- nothing more to fix.
test("--fix: each fixable lint's fixture becomes its .fixed.lua", function()
  local src = TEMP .. "/fix"
  local dir = assert(fs.temp_dir())
  local names = {}
  for _, name in ipairs(assert(fs.list(src))) do
    if not name:find("%.fixed%.lua$") then
      names[#names + 1] = name
      assert(fs.write(dir .. "/" .. name, assert(fs.read(src .. "/" .. name))))
    end
  end
  test.eq(#names, 6)
  local r = assert(process.run({ LUNA, "lint", "--fix", "--format", "short", "." },
    { cwd = dir, env = { LUNA_LANG = "en" }, timeout = 120 }))
  test.ok(r.stdout:find("^luna lint: fixed 10 problem%(s%) in 5 file%(s%)\n"), r.stdout)
  for _, name in ipairs(names) do
    test.eq(fs.read(dir .. "/" .. name), fs.read(src .. "/" .. name:gsub("%.lua$", ".fixed.lua")), name)
  end
  r = assert(process.run({ LUNA, "lint", "--fix", "--format", "short", "." },
    { cwd = dir, env = { LUNA_LANG = "en" }, timeout = 120 }))
  test.ok(not r.stdout:find("fixed", 1, true), r.stdout)
  fs.remove(dir, { recursive = true })
end)
