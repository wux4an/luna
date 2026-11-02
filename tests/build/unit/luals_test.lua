-- luna.cmd.lib.luals: finding LuaLS next to luna and running it with
-- luna's settings (internals/specs/luals.md). Needs `xmake` to have installed it.
local fs = require("@std.fs")
local test = require("@std.test")
local luals = require("luna.cmd.lib.luals")
local internal = require("luna.internal")

local HOME = internal.prefix() .. "/lib/luna/tools/luals"

-- Every file under dir with its size and mtime: what a run must not change.
-- LuaLS writes a debug copy to <its root>/log/middleScript.lua whatever it
-- is told (script/library.lua); that directory is left out.
local function listing(dir)
  local out = {}
  for entry in fs.walk(dir) do
    if entry.name == "log" and entry.type == "dir" then entry:skip() end
    if entry.type == "file" then
      local info = fs.stat(entry.path)
      out[#out + 1] = ("%s %d %s"):format(entry.path, info.size, tostring(info.mtime))
    end
  end
  table.sort(out)
  return out
end

test("found next to luna", function()
  test.eq(luals.home(), HOME)
end)

test("missing: a message that says how to get it", function()
  local dir = assert(fs.temp_dir())
  local home, message = luals.home(dir)
  test.eq(home, nil)
  test.ok(message:find(dir .. "/lib/luna/tools/luals", 1, true), message)
  test.ok(message:find("xmake", 1, true), message)
  fs.remove(dir, { recursive = true })
end)

test("check: diagnostics with luna's settings, nothing written in the project or the install", function()
  local project, install = listing("tests/luals/fixtures/std"), listing(HOME)
  local diagnostics = assert(luals.check("tests/luals/fixtures/std"))
  local codes = {}
  for _, d in ipairs(diagnostics) do codes[#codes + 1] = d.code .. ":" .. d.line end
  table.sort(codes)
  -- std-alias: luna's own lint (the plugin's), on the alias the fixture uses.
  test.eq(codes, { "param-type-mismatch:5", "std-alias:4", "undefined-field:5" })
  test.ok(diagnostics[1].file:find("tests/luals/fixtures/std/main.lua", 1, true), diagnostics[1].file)
  test.eq(listing("tests/luals/fixtures/std"), project)
  test.eq(listing(HOME), install)
end)

test("check: a clean directory gives an empty list", function()
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/ok.lua", "local x = 1\nprint(x)\n"))
  test.eq(assert(luals.check(dir)), {})
  fs.remove(dir, { recursive = true })
end)

test("check: modules resolve as luna run finds them, nothing else", function()
  local codes = {}
  -- (What luna's default levels keep: the doc group's lints are allow.)
  local levels = require("luna.cmd.lint.levels").resolve()
  for _, d in ipairs(assert(luals.check("tests/luals/fixtures/paths"))) do
    if levels[d.code] ~= "allow" then
      codes[#codes + 1] = d.file:match("[^/]+$") .. ":" .. d.code .. ":" .. d.line .. ":" .. d.column
    end
  end
  test.eq(codes, { "main.lua:param-type-mismatch:6:24" })
end)

test("check: a file is checked alone, with its directory's modules", function()
  local diagnostics = assert(luals.check("tests/luals/fixtures/std/main.lua"))
  test.eq(#diagnostics, 3)
  for _, d in ipairs(diagnostics) do test.ok(d.file:find("fixtures/std/main.lua", 1, true), d.file) end
end)

test("check: a file is checked with what it requires, not its whole directory", function()
  -- A sibling not required is never loaded by `luna run`: its global is
  -- not there, and LuaLS must not see it (nor spend time on it).
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/main.lua", 'local util = require("lib.util")\nhelper()\nutil.twice("x")\n'))
  assert(fs.write(dir .. "/lib/util.lua", "---@param n number\nlocal function twice(n) return n * 2 end\n"
    .. "return {twice = twice}\n", { parents = true }))
  assert(fs.write(dir .. "/other.lua", "function helper() end\n"))
  local codes = {}
  for _, d in ipairs(assert(luals.check(dir .. "/main.lua", { cache = false }))) do
    codes[#codes + 1] = d.code .. ":" .. d.line
    test.eq(d.file, dir .. "/main.lua")
  end
  table.sort(codes)
  test.eq(codes, { "param-type-mismatch:3", "undefined-global:2" })
  fs.remove(dir, { recursive = true })
end)

test("check: a missing path, an error with a message", function()
  local diagnostics, message = luals.check("tests/luals/fixtures/nope")
  test.eq(diagnostics, nil)
  test.ok(message and message:find("tests/luals/fixtures/nope", 1, true), message)
end)

test("run_script: luna's scripts run inside LuaLS", function()
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/s.lua", 'io.write(select("#", ...), " ", (...), " ", type(require("code_format")))\n'))
  local result = assert(luals.run_script(dir .. "/s.lua", { "a", "b" }))
  test.eq({ result.code, result.stdout }, { 0, "2 a table" })
  fs.remove(dir, { recursive = true })
end)
