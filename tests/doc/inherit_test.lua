-- luna doc's inherited docs and re-exports (internals/specs/luna-doc.md): a
-- member without docs shows its parent's, marked; a value a module takes
-- from another is listed under Re-exports, linked to where it is
-- documented, and has no card of its own.
local fs = require("@std.fs")
local test = require("@std.test")
local model = require("luna.cmd.doc.model")
local site = require("luna.cmd.doc.site")
local config = require("luna.cmd.lib.config")

local DIR = require("luna.internal").prefix() .. "/lib/luna/doc"

local SHAPES = table.concat({
  "-- Shapes.",
  'local fs = require("@std.fs")',
  'local util = require("util")',
  "",
  "---@class Shape",
  "local Shape = {}",
  "Shape.__index = Shape",
  "",
  "--- The area of the shape.",
  "---@return number",
  "function Shape:area() return 0 end",
  "",
  "---@class Square: Shape",
  "local Square = setmetatable({}, { __index = Shape })",
  "Square.__index = Square",
  "",
  "---@return number",
  "function Square:area() return 1 end",
  "",
  "local shapes = {}",
  "",
  "--- A square.",
  "---@return Square",
  "function shapes.square() return setmetatable({}, Square) end",
  "",
  "shapes.read = fs.read",
  "shapes.twice = util.twice",
  "",
  "return shapes",
  "",
}, "\n")

local UTIL = "-- Helpers.\nlocal util = {}\n\n--- Twice a number.\n---@param n number\n---@return number\n"
  .. "function util.twice(n) return n * 2 end\n\nreturn util\n"

test("a member without docs takes its parent's; a module's re-exports link to where they are documented", function()
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n'))
  assert(fs.write(dir .. "/src/shapes.lua", SHAPES, { parents = true }))
  assert(fs.write(dir .. "/src/util.lua", UTIL))
  local ok, err = pcall(function()
    local m = assert(model.build({ project = assert(config.load(dir)) }))
    local _, square = model.find(m, "Square:area")
    test.eq({ square.doc, square.doc_from }, { "The area of the shape.", "Shape" })
    local _, shapes = model.find(m, "shapes")
    local reexports = {}
    for _, item in ipairs(shapes.reexports) do reexports[#reexports + 1] = item.path .. " = " .. item.reexport end
    test.eq(reexports, { "shapes.read = fs.read", "shapes.twice = util.twice" })
    for _, item in ipairs(shapes.values) do test.ok(not item.reexport, item.path) end
    local pages = site.pages(m, { title = "p", dir = DIR })
    local page = pages["shapes.html"]
    test.ok(page:find('<a class="mono" href="util.html#util.twice">shapes.<wbr>twice</a>', 1, true), page)
    test.ok(not page:find('id="shapes.twice"', 1, true), "no card of its own")
    test.ok(pages["Square.html"]:find("docs from Shape", 1, true))
  end)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end)
