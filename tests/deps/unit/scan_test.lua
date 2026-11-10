-- What tidy reads from the code: literal requires, optional ones (pcall(require, "x")) and dynamic uses
-- (review finding M3).
local fs = require("@std.fs")
local test = require("@std.test")
local scan = require("luna.cmd.deps.scan")

local function project(files)
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n'))
  for name, text in pairs(files) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  return require("luna.cmd.lib.config").load(dir), dir
end

test("pcall(require, \"x\") is an optional use of x, with its place; not a missing module", function()
  local config, dir = project({
    ["src/main.lua"] =
    'local ok, json = pcall(require, "json")\nlocal a = require("inspect")\n',
  })
  local found, optional = scan.requires(config)
  test.eq(found, { inspect = { "src/main.lua:2" } })
  test.eq(optional, { json = { "src/main.lua:1" } })
  fs.remove(dir, { recursive = true })
end)

test("a require that is not a literal is a dynamic use, with its place", function()
  local config, dir = project({
    ["src/main.lua"] = 'local name = "json"\nlocal r = require\nlocal j = r(name)\nlocal k = require(name)\n'
      .. 'local ok = xpcall(require, print, "x")\n',
  })
  local found, optional, dynamic = scan.requires(config)
  test.eq({ found, optional }, { {}, {} })
  test.eq(dynamic, { "src/main.lua:2", "src/main.lua:4", "src/main.lua:5" })
  fs.remove(dir, { recursive = true })
end)

test("a literal require inside a pcall'd function is an ordinary require", function()
  local config, dir = project({ ["src/main.lua"] = 'local ok = pcall(function() return require("json") end)\n' })
  local found, optional, dynamic = scan.requires(config)
  test.eq(found, { json = { "src/main.lua:1" } })
  test.eq({ optional, dynamic }, { {}, {} })
  fs.remove(dir, { recursive = true })
end)
