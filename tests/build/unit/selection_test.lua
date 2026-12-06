-- tests/lib/suites.lua's selection (internals/specs/test-selection.md): the reach maps decide, the narrow
-- rules cover what no trace sees, a stale or missing map falls back to the suite rules, and a path that
-- nothing knows is reported, never turned into `quick`.
package.path = "./tests/lib/?.lua;" .. package.path
local test = require("@std.test")
local suites = require("suites")

local ITEMS = {
  { id = "tests/std/http_test.lua", suite = "std" },
  { id = "tests/std/http_client_test.lua", suite = "std" },
  { id = "tests/std/yaml_test.lua", suite = "std" },
  { id = "tests/fmt/fmt_test.lua", suite = "fmt" },
  { id = "tests/lsp/format_test.lua", suite = "lsp" },
  { id = "tests/lsp/hover_test.lua", suite = "lsp" },
  { id = "tests/doc/build_test.lua", suite = "doc" },
  { id = "tests/doc/model_test.lua", suite = "doc" },
  { id = "tests/doc/site_test.lua", suite = "doc" },
  { id = "tests/luals/luals_test.lua", suite = "luals" },
  { id = "tests/build/unit/i18n_test.lua", suite = "build" },
  { id = "tests/build/unit/resolve_test.lua", suite = "build" },
  { id = "tests/build/build.sh", suite = "build" },
  { id = "tests/compiler/smoke.sh", suite = "compiler" },
  { id = "tests/compiler/tools.sh", suite = "tools" },
}

-- What each item reached when it was recorded (a "dir/" entry is a whole directory).
local MAPS = {
  ["tests/std/http_test.lua"] = { "src/std/http/http.lua", "src/std/http/server.lua", "src/std/http/", "src/std/test/test.lua" },
  ["tests/std/http_client_test.lua"] = { "src/std/http/http.lua", "src/std/http/client.lua", "src/std/http/",
    "src/std/test/test.lua" },
  ["tests/std/yaml_test.lua"] = { "src/std/yaml/yaml.lua", "src/std/yaml/", "src/std/test/test.lua" },
  ["tests/fmt/fmt_test.lua"] = { "src/cmd/fmt/format.lua", "src/cmd/fmt/fmt.lua", "src/cmd/lib/luals.lua" },
  ["tests/lsp/format_test.lua"] = { "src/cmd/fmt/format.lua", "src/cmd/lsp/lsp.lua", "src/cmd/lib/luals.lua" },
  ["tests/lsp/hover_test.lua"] = { "src/cmd/lsp/lsp.lua", "src/cmd/lib/luals.lua" },
  ["tests/doc/build_test.lua"] = { "src/cmd/doc/site.lua", "tests/doc/fixtures/project/Luna.toml" },
  ["tests/doc/model_test.lua"] = { "src/cmd/doc/model.lua" },
  ["tests/doc/site_test.lua"] = { "src/cmd/doc/site.lua" },
  ["tests/luals/luals_test.lua"] = { "src/cmd/lib/luals.lua" },
  ["tests/build/unit/i18n_test.lua"] = { "src/cmd/lib/i18n.lua", "src/i18n/es.lua" },
  ["tests/build/unit/resolve_test.lua"] = { "src/cmd/build/resolve.lua" },
  ["tests/build/build.sh"] = { "src/cmd/build/build.lua" },
  ["tests/compiler/smoke.sh"] = {},
  ["tests/compiler/tools.sh"] = {},
}

local TEXT = {
  ["tests/doc/build_test.lua"] = 'local PROJECT = "tests/doc/fixtures/project"\n-- the guides of docs/ and lib/luna/docs',
  ["tests/doc/model_test.lua"] = "local model = std_source",
  ["tests/doc/site_test.lua"] = "-- a project's own site",
  ["tests/build/unit/resolve_test.lua"] = "fixtures/stdlua",
}

local function choose(changed, opts)
  opts = opts or {}
  local maps = {}
  for id, paths in pairs(opts.maps or MAPS) do maps[id] = paths end
  for _, id in ipairs(opts.drop or {}) do maps[id] = nil end
  return suites.select({
    changed = changed,
    items = opts.items or ITEMS,
    maps = maps,
    text = function(id) return TEXT[id] end,
  })
end

local function ids(selected)
  local out = {}
  for i, item in ipairs(selected.items) do out[i] = item.id end
  return table.concat(out, " ")
end

test("a change reaches the items whose map holds it, and nothing else", function()
  test.eq(ids(choose({ "src/cmd/fmt/format.lua" })), "tests/fmt/fmt_test.lua tests/lsp/format_test.lua")
  test.eq(ids(choose({ "src/cmd/lsp/lsp.lua" })), "tests/lsp/format_test.lua tests/lsp/hover_test.lua")
end)

test("a changed @std file selects the modules' tests through their maps (and the doc and LuaLS readers), not fmt",
  function()
    local got = ids(choose({ "src/std/http/server.lua" }))
    test.ok(got:find("tests/std/http_test.lua", 1, true), got)
    test.ok(not got:find("fmt_test", 1, true) and not got:find("yaml", 1, true), got)
    test.ok(got:find("tests/luals/luals_test.lua", 1, true), "LuaLS reads @std as its library: " .. got)
    test.ok(got:find("tests/doc/model_test.lua", 1, true), "a doc test that reads @std's docs: " .. got)
    test.ok(not got:find("tests/doc/site_test.lua", 1, true), got)
  end)

test("a change of code alone in an @std file leaves the doc tests that read its docs", function()
  local result = suites.select({
    changed = { "src/std/http/server.lua" },
    items = ITEMS,
    maps = MAPS,
    text = function(id) return TEXT[id] end,
    comments_changed = function() return false end,
  })
  local got = ids(result)
  test.ok(got:find("tests/std/http_test.lua", 1, true) and got:find("tests/luals/luals_test.lua", 1, true), got)
  test.ok(not got:find("tests/doc/", 1, true), got)
  result = suites.select({
    changed = { "src/std/http/server.lua" },
    items = ITEMS,
    maps = MAPS,
    text = function(id) return TEXT[id] end,
    comments_changed = function() return true end,
  })
  test.ok(ids(result):find("tests/doc/model_test.lua", 1, true))
end)

test("a directory entry of a map covers everything below it (a native module's C)", function()
  local got = ids(choose({ "src/std/http/h1.c" }))
  test.eq(got, "tests/std/http_client_test.lua tests/std/http_test.lua")
end)

test("a test file, and what only it reads, select it", function()
  test.eq(ids(choose({ "tests/fmt/fmt_test.lua" })), "tests/fmt/fmt_test.lua")
  local got = ids(choose({ "tests/std/yaml_data/x.yaml" }))
  test.eq(got, "tests/std/yaml_test.lua")
  got = ids(choose({ "tests/std/http_cases.lua" }))
  test.eq(got, "tests/std/http_client_test.lua tests/std/http_test.lua")
end)

test("a fixture selects the tests whose map holds it, else those that name it, else its directory's", function()
  test.eq(ids(choose({ "tests/doc/fixtures/project/Luna.toml" })), "tests/doc/build_test.lua")
  test.eq(ids(choose({ "tests/build/fixtures/stdlua/main.lua" })), "tests/build/unit/resolve_test.lua")
  local got = ids(choose({ "tests/lsp/fixtures/x/y.lua" }))
  test.eq(got, "tests/lsp/format_test.lua tests/lsp/hover_test.lua")
end)

test("an item without a map runs when the suite rules say its suite can be affected", function()
  local got = ids(choose({ "src/cmd/fmt/format.lua" }, { drop = { "tests/lsp/format_test.lua" } }))
  -- the old rule of src/cmd/fmt/* is build, fmt and lsp: the unmapped lsp item runs, the mapped hover one does not
  test.eq(got, "tests/fmt/fmt_test.lua tests/lsp/format_test.lua")
  got = ids(choose({ "src/cmd/fmt/format.lua" }, { drop = { "tests/doc/model_test.lua", "tests/luals/luals_test.lua" } }))
  test.ok(not got:find("tests/doc/model_test.lua", 1, true) and not got:find("luals", 1, true), got)
end)

test("a path no map and no narrow rule knows falls back to the suite rules, and says so", function()
  local result = choose({ "src/cmd/fmt/newfile.lua" })
  test.eq(ids(result), "tests/build/build.sh tests/build/unit/i18n_test.lua tests/build/unit/resolve_test.lua " ..
    "tests/fmt/fmt_test.lua tests/lsp/format_test.lua tests/lsp/hover_test.lua")
  test.ok(result.items[1].why[1]:find("suite rule", 1, true), result.items[1].why[1])
  test.ok(result.items[1].why[1]:find("src/cmd/fmt/newfile.lua", 1, true), result.items[1].why[1])
end)

test("a path that nothing knows selects nothing and is reported, never `quick`", function()
  local result = choose({ "Justfile" })
  test.eq(#result.items, 0)
  test.eq(result.unreached[1].path, "Justfile")
  result = choose({ "docs/guides/x.md", "README.md", "internals/specs/a.md" })
  test.eq(ids(result), "tests/doc/build_test.lua", "only the guide reaches a doc test that reads guides")
  test.eq(#result.unreached, 0, "documentation that no test reads is not a surprise")
end)

test("the narrow rules: the build's files, the backend, luna's C, the catalogs", function()
  test.eq(ids(choose({ "xmake.lua" })),
    "tests/build/build.sh tests/build/unit/i18n_test.lua tests/build/unit/resolve_test.lua")
  test.eq(ids(choose({ "src/backend/driver.cpp" })), "tests/compiler/smoke.sh tests/compiler/tools.sh")
  test.eq(ids(choose({ "src/i18n/es.lua" })), "tests/build/unit/i18n_test.lua")
  local got = ids(choose({ "src/runtime/runtime.c" }))
  test.ok(got:find("tests/build/build.sh", 1, true) and got:find("tests/std/yaml_test.lua", 1, true), got)
end)

test("a map recorded by another version of the item does not exist: the item is unmapped", function()
  local maps = {}
  for id, paths in pairs(MAPS) do maps[id] = paths end
  maps["tests/fmt/fmt_test.lua"] = nil -- the driver drops stale maps before it selects
  local got = ids(choose({ "src/cmd/fmt/format.lua" }, { maps = maps }))
  test.ok(got:find("tests/fmt/fmt_test.lua", 1, true), got)
end)

test("every chosen item says why, by the first paths that chose it", function()
  local result = choose({ "src/cmd/fmt/format.lua", "src/cmd/fmt/fmt.lua" })
  test.eq(result.items[1].id, "tests/fmt/fmt_test.lua")
  test.eq(#result.items[1].why, 2)
  test.ok(result.items[1].why[1]:find("src/cmd/fmt/format.lua", 1, true))
  test.ok(result.items[1].why[1]:find("reach", 1, true))
  test.eq(#choose({ "src/cmd/lsp/lsp.lua" }).items[1].why, 1)
end)

test("items are in the order of the suites, then by name", function()
  test.eq(ids(choose({ "src/cmd/lib/luals.lua" })),
    "tests/luals/luals_test.lua tests/fmt/fmt_test.lua tests/lsp/format_test.lua tests/lsp/hover_test.lua")
end)

test("items(): the tests of a layout's directories and its scripts", function()
  local found = suites.items({
    tests = function(dir)
      local files = { ["tests/lint"] = { "tests/lint/a_test.lua" }, ["tests/build/unit"] = { "tests/build/unit/b_test.lua" } }
      return files[dir] or {}
    end,
    exists = function(path) return path ~= "tests/project/build.sh" end,
  })
  local by = {}
  for _, item in ipairs(found) do by[item.id] = item.suite end
  test.eq(by["tests/lint/a_test.lua"], "lint")
  test.eq(by["tests/build/unit/b_test.lua"], "build")
  test.eq(by["tests/build/build.sh"], "build")
  test.eq(by["tests/compiler/tools.sh"], "tools")
  test.eq(by["tests/project/build.sh"], nil, "a script that is not there is not an item")
  test.eq(by["tests/std/yaml_test.lua"], nil)
end)

test("plan entries: the chosen items per suite, in the order of the suites", function()
  local plan = suites.plan(choose({ "src/cmd/fmt/format.lua", "src/std/http/server.lua" }))
  local out = {}
  for i, entry in ipairs(plan) do out[i] = entry.suite .. "=" .. #entry.files end
  test.eq(table.concat(out, " "), "luals=1 fmt=1 lsp=1 doc=2 std=2")
end)

test("the reach key of an item is its path with the slashes turned into percent signs", function()
  test.eq(suites.key("tests/std/yaml_test.lua"), "tests%std%yaml_test.lua")
end)

test("a std item names its module", function()
  test.eq(suites.module("tests/std/yaml_test.lua"), "yaml")
  test.eq(suites.module("tests/std/http_client_test.lua"), "http")
  test.eq(suites.module("tests/fmt/fmt_test.lua"), nil)
end)
