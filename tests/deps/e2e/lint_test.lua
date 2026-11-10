-- Dependencies for luna lint, luna build's reports and luna lsp: their modules are a
-- library (types known, no unknown-module trouble) and their own code is never reported.
package.path = "tests/deps/e2e/?.lua;tests/lsp/lib/?.lua;" .. package.path
local client = require("client")
local fs = require("@std.fs")
local harness = require("harness")
local json = require("@std.json")
local test = require("@std.test")

local TYPED = [[
---Doubles a number.
---@param n number
---@return number
local function double(n)
  local unused = 1
  local name = "x"
  pcall(function() return require(name) end)
  return n * 2
end

return { double = double }
]]

local h, dir, parent
test.before_each(function()
  local spec = harness.spec()
  spec.repos["ana/typed"] = { versions = { { tag = "v1.0.0", files = { ["typed.lua"] = TYPED } } } }
  h = harness.start(spec)
  dir, parent = harness.project(h)
  local r = harness.luna(h, { "add", "github.com/ana/typed" }, { cwd = dir })
  assert(r.code == 0, r.stderr)
end)
test.after_each(function()
  h.stop()
  fs.remove(parent, { recursive = true })
end)

local function luna(args) return harness.luna(h, args, { cwd = dir }) end

test("luna lint: the dependency's modules are known, and its own code is never reported", function()
  assert(fs.write(dir .. "/src/main.lua", 'local typed = require("typed")\nprint(typed.double(2))\n'))
  local r = luna({ "lint" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(not (r.stdout .. r.stderr):find("typed", 1, true), r.stdout .. r.stderr)
end)

test("luna lint: types come from the dependency's annotations", function()
  assert(fs.write(dir .. "/src/main.lua", 'local typed = require("typed")\nprint(typed.double("not a number"))\n'))
  local r = luna({ "lint", "--format", "short" })
  test.ok((r.stdout .. r.stderr):find("src/main.lua", 1, true), r.stdout .. r.stderr)
  test.ok(not (r.stdout .. r.stderr):find("typed.lua", 1, true), r.stdout .. r.stderr)
end)

test("luna build: no warning or lint of the dependency's code, whatever path it has", function()
  assert(fs.write(dir .. "/src/main.lua", 'local typed = require("typed")\nprint(typed.double(2))\n'))
  local r = luna({ "build" })
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(not (r.stdout .. r.stderr):find("W0301", 1, true), r.stdout .. r.stderr)
  test.ok(not (r.stdout .. r.stderr):find(".luna/deps", 1, true), r.stdout .. r.stderr)
end)

test("luna lsp: a hover on the dependency's function shows its documentation", function()
  assert(fs.write(dir .. "/src/main.lua", 'local typed = require("typed")\nprint(typed.double(2))\n'))
  local cache = assert(fs.realpath(assert(fs.temp_dir())))
  local c = client.start(assert(fs.realpath(dir)), cache)
  c:initialize()
  local uri = c:open("src/main.lua")
  local hover = c:ask("textDocument/hover", uri, 1, 13)
  local text = json.encode(hover.result or {})
  test.ok(text:find("Doubles a number", 1, true), text)
  test.eq(c:stop(), 0)
  fs.remove(cache, { recursive = true })
end)
