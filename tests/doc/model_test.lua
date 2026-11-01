-- luna doc's model (luna.cmd.doc.model) of a fixture project, against its
-- snapshot (`luna test --update-snapshots tests/doc` rewrites it).
local test = require("@std.test")
local model = require("luna.cmd.doc.model")
local config = require("luna.cmd.lib.config")

local function project_model(name)
  local root = assert(config.find("tests/doc/fixtures/" .. name))
  local project = assert(config.load(root))
  local m = assert(model.build({ project = project }))
  m.names, m.root = nil, nil -- checked below, and a path of this machine
  return m
end

test("a project: modules by their require names, items, classes, the program", function()
  test.snapshot(project_model("project"))
end)

test("names: module items, methods with :, types, and links resolved from the module", function()
  local root = assert(config.find("tests/doc/fixtures/project"))
  local m = assert(model.build({ project = assert(config.load(root)) }))
  test.eq(model.lookup(m, "greet.hello").path, "greet.hello")
  test.eq(model.lookup(m, "hello", "greet").path, "greet.hello")
  test.eq(model.lookup(m, "User:greeting").path, "User:greeting")
  test.eq(model.lookup(m, "User.greeting").path, "User:greeting")
  test.eq(model.lookup(m, "slug").path, "slug")
  test.eq(model.lookup(m, "nope"), nil)
  local default
  for _, v in ipairs(m.modules[2].values) do if v.name == "default" then default = v end end
  test.eq(default.links, { hello = "greet.hello", ["greet.nope"] = false })
end)

test("module names: the deepest directory that holds the file", function()
  test.eq(model.module_name("src/greet.lua", { "src", "src/lib" }), "greet")
  test.eq(model.module_name("src/lib/slug.lua", { "src", "src/lib" }), "slug")
  test.eq(model.module_name("src/models/user.lua", { "src", "src/lib" }), "models.user")
  test.eq(model.module_name("tests/x_test.lua", { "src", "src/lib" }), nil)
  test.eq(model.module_name("a.lua", { "", "lib" }), "a")
end)

test("an item is listed once, even when the module's class and its table both have it", function()
  local m = assert(model.std())
  for _, mod in ipairs(m.modules) do
    local seen = {}
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do
        test.ok(not seen[item.path], item.path)
        seen[item.path] = true
      end
    end
  end
end)
