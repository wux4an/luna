-- luna doc's annotations (internals/specs/luna-doc.md, "Annotations shown"):
-- an alias's and an enum's values, a class's operators, @version and
-- @generic, overloads and @example files in every output, and the items
-- of a nested table (fixtures/annotations).
local env = require("@std.env")
local process = require("@std.process")
local test = require("@std.test")
local model = require("luna.cmd.doc.model")
local site = require("luna.cmd.doc.site")
local config = require("luna.cmd.lib.config")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local FIXTURE = "tests/doc/fixtures/annotations"
local DIR = require("luna.internal").prefix() .. "/lib/luna/doc"

local function build()
  local root = assert(config.find(FIXTURE))
  return assert(model.build({ project = assert(config.load(root)) })), root
end

local function doc(name)
  return assert(process.run({ LUNA, "doc", name }, {
    cwd = FIXTURE, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  })).stdout
end

test("the model: values with their docs, operators, versions, generics, a nested table's items", function()
  local m = build()
  local _, mode = model.find(m, "shapes.mode", "type")
  test.eq(mode.values, { { value = '"fast"', doc = "Go fast" }, { value = '"slow"', doc = "Take your time" } })
  test.eq(mode.doc, "")
  local _, color = model.find(m, "shapes.color", "type")
  test.eq(color.values, { { name = "red", value = "1", doc = "The red one." }, { name = "green", value = "2" } })
  local _, vec = model.find(m, "shapes.vec", "type")
  test.eq(vec.operators, { "add(shapes.vec): shapes.vec" })
  local _, id = model.find(m, "shapes.id")
  test.eq({ id.version, id.generics, id.signature.overloads }, { "5.1, JIT", { "T" }, { "fun(): nil" } })
  local _, run = model.find(m, "shapes.sub.run")
  test.eq(run and run.doc, "Runs it.")
end)

test("the terminal shows them all, an enum before the field it is", function()
  local id = doc("shapes.id")
  test.ok(id:find("Lua 5.1, JIT", 1, true) and id:find("<T>", 1, true), id)
  test.ok(id:find("fun(): nil", 1, true), "the overload")
  test.ok(id:find("print(shapes.id(1))", 1, true), "the example file")
  local color = doc("shapes.color")
  test.ok(color:find("red = 1", 1, true) and color:find("The red one.", 1, true), color)
  test.ok(doc("shapes.vec"):find("add(shapes.vec): shapes.vec", 1, true))
  test.ok(doc("shapes.sub.run"):find("Runs it.", 1, true))
end)

test("the site's pages show them", function()
  local m, root = build()
  local pages = site.pages(m, { title = "p", dir = DIR, root = root })
  test.ok(pages["shapes.mode.html"]:find("Go fast", 1, true))
  test.ok(pages["shapes.color.html"]:find("red = 1", 1, true))
  test.ok(pages["shapes.vec.html"]:find('id="operators"', 1, true))
  test.ok(pages["shapes.html"]:find("Lua 5.1, JIT", 1, true))
  test.ok(pages["shapes.html"]:find('id="shapes.sub.run"', 1, true))
end)
