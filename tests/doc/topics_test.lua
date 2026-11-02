-- luna doc's Topics (internals/specs/luna-doc.md): a module's `# Topics`
-- groups its items on its page and in Markdown, in the author's order,
-- with "Other" for the rest; a name that is no item is a lint.
local fs = require("@std.fs")
local test = require("@std.test")
local export = require("luna.cmd.doc.export")
local lints = require("luna.cmd.doc.lints")
local model = require("luna.cmd.doc.model")
local site = require("luna.cmd.doc.site")
local config = require("luna.cmd.lib.config")
local levels = require("luna.cmd.lint.levels")

local DIR = require("luna.internal").prefix() .. "/lib/luna/doc"

local SOURCE = table.concat({
  "-- Shapes.",
  "--",
  "-- # Topics",
  "--",
  "-- ## Making",
  "-- - [`square`]",
  "-- - [`circle`] and some words",
  "--",
  "-- ## Measuring",
  "-- - [`area`]",
  "-- - [`shape.nope`]",
  "local shape = {}",
  "",
  "--- The area.",
  "function shape.area(s) return s end",
  "--- A circle.",
  "function shape.circle(r) return r end",
  "--- A square.",
  "function shape.square(n) return n end",
  "--- Leftover.",
  "function shape.zoom(s) return s end",
  "--- A value.",
  "shape.unit = 1",
  "",
  "return shape",
  "",
}, "\n")

test("model.topics: the groups and their names, and the docs without them", function()
  local doc, topics = model.topics(
    "Shapes.\n\n# Topics\n\n## A\n- [`x`]\n- [`y`] words\n\n## B\n* [`z`]\n\n# Notes\n\nMore.")
  test.eq(doc, "Shapes.\n\n# Notes\n\nMore.")
  test.eq(topics, { { title = "A", names = { "x", "y" } }, { title = "B", names = { "z" } } })
  test.eq({ model.topics("No topics.\n```lua\n# Topics\n```") }, { "No topics.\n```lua\n# Topics\n```" })
end)

local function with_model(fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n'))
  assert(fs.write(dir .. "/src/shape.lua", SOURCE, { parents = true }))
  local ok, err = pcall(function()
    local m = assert(model.build({ project = assert(config.load(dir)) }))
    fn(m, dir)
  end)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

test("the page and the Markdown follow the Topics; the rest is in Other; a name that is no item is a lint", function()
  with_model(function(m, dir)
    local mod = m.modules[1]
    test.eq(mod.doc, "Shapes.")
    local page = site.pages(m, { title = "p", dir = DIR })["shape.html"]
    local making, measuring, other = page:find('id="topic-1">Making', 1, true),
      page:find('id="topic-2">Measuring', 1, true), page:find('id="other">Other', 1, true)
    test.ok(making and measuring and other and making < measuring and measuring < other, page)
    local square, circle = page:find('href="#shape.square"', 1, true), page:find('href="#shape.circle"', 1, true)
    test.ok(square < circle, "the author's order")
    local text = export.markdown(m, "p")["shape.md"]
    test.ok(text:find("## Making\n\n- [`shape.square`]", 1, true), text)
    test.ok(text:find("- [`shape.unit`](shape.md) — A value.\n- [`shape.zoom`]", 1, true), text)
    local found = lints.check(m, { root = dir, levels = levels.resolve() })
    test.eq(#found, 1)
    test.eq({ found[1].name, found[1].line, found[1].column }, { "topics-unknown-item", 11, 6 })
  end)
end)
