-- `luna graph` end to end, as the real binary with an empty environment: every format, -o, a project's entry,
-- --deps with a lock, --sizes, and the "Module graph" page of luna doc (internals/specs/luna-graph.md).
local env = require("@std.env")
local fs = require("@std.fs")
local json = require("@std.json")
local process = require("@std.process")
local test = require("@std.test")
local xml = require("@std.xml")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local CACHE = os.getenv("LUNA_CACHE_DIR") or assert(fs.temp_dir({ prefix = "luna-graph-cache-" }))

local TMP = assert(fs.temp_dir({ prefix = "luna-graph-e2e-" }))
assert(fs.copy("tests/graph/fixtures", TMP, { recursive = true, overwrite = true }))
test.after_all(function() fs.remove(TMP, { recursive = true }) end)

local function luna(args, cwd)
  local command = { LUNA }
  for _, argument in ipairs(args) do command[#command + 1] = argument end
  return assert(process.run(command, {
    cwd = cwd or TMP .. "/plain",
    env = { LUNA_CACHE_DIR = CACHE },
    clear_env = true,
    timeout = 300,
  }))
end

local function ok(args, cwd)
  local result = luna(args, cwd)
  test.eq({ result.code, result.stderr }, { 0, "" })
  return result.stdout
end

test("the tree of the project's entry is the default", function()
  test.eq(ok({ "graph" }), table.concat({
    "src/main.lua",
    "├── greet",
    "│   ├── util",
    "│   └── @std.tablex",
    "├── util ↑",
    "├── @std.tablex ↑",
    "└── @std.int64 ◆",
    "",
  }, "\n"))
end)

test("a file is the entry, from any directory, and cycles are listed", function()
  local out = ok({ "graph", TMP .. "/cycles/main.lua" }, TMP)
  test.ok(out:find("a ↺", 1, true), out)
  test.ok(out:find("cycles:\n  a → b → a\n  c → d → e → c\n", 1, true), out)
end)

test("--format grouped", function()
  local out = ok({ "graph", "--format", "grouped" })
  test.ok(out:find("project (3)", 1, true) and out:find("@std (2)", 1, true), out)
  test.ok(out:find("used by: greet, src/main.lua", 1, true), out)
  test.ok(not out:find("required", 1, true))
end)

test("--format dot and json carry the same graph", function()
  local dot = ok({ "graph", "--format", "dot" })
  test.ok(dot:find('"greet" -> "util" [label="1"]', 1, true), dot)
  local decoded = assert(json.decode(ok({ "graph", "--format", "json" })))
  test.eq(decoded.version, 1)
  test.eq(#decoded.nodes, 5)
  test.eq(#decoded.edges, 6)
end)

test("--focus puts used by above and depends on below; an unknown module is E1503", function()
  local out = ok({ "graph", "--focus", "greet" })
  test.ok(out:find("used by", 1, true) < out:find("depends on", 1, true), out)
  local bad = luna({ "graph", "--focus", "nope" })
  test.eq(bad.code, 1)
  test.ok(bad.stderr:find("E1503", 1, true), bad.stderr)
end)

test("--depth cuts the tree", function()
  local out = ok({ "graph", "--depth", "1" })
  test.ok(out:find("greet …", 1, true), out)
  test.ok(not out:find("util\n", 1, true) or out:find("util ↑", 1, true), out)
end)

test("--std expands @std's parts", function()
  fs.write(TMP .. "/j.lua", 'require("@std.json")\n')
  local plain = ok({ "graph", TMP .. "/j.lua" }, TMP)
  local expanded = ok({ "graph", "--std", TMP .. "/j.lua" }, TMP)
  test.ok(plain:find("@std.json ◆", 1, true) and not plain:find("native", 1, true), plain)
  test.ok(expanded:find("@std.json.native ◆", 1, true), expanded)
end)

test("an image goes to -o or to a pipe, never to the screen's terminal", function()
  local file = TMP .. "/out.svg"
  test.eq(ok({ "graph", "--format", "svg", "-o", file }), "")
  assert(xml.decode(assert(fs.read(file))))
  assert(xml.decode(ok({ "graph", "--format", "svg" })))
end)

for _, mode in ipairs({ "down", "right", "radial" }) do
  for _, style in ipairs({ "box", "dot" }) do
    test(("--layout %s --style %s makes a valid SVG"):format(mode, style), function()
      local text = ok({ "graph", "--format", "svg", "--layout", mode, "--style", style })
      assert(xml.decode(text))
      test.ok(text:find("@std.int64", 1, true))
    end)
  end
end

test("--layout without svg is a usage error", function()
  local result = luna({ "graph", "--layout", "right" })
  test.eq(result.code, 2)
end)

test("a project without a Lua entry asks for a file (E1501)", function()
  local result = luna({ "graph" }, TMP .. "/noentry")
  test.eq(result.code, 1)
  test.ok(result.stderr:find("E1501", 1, true), result.stderr)
end)

test("-o to a place that cannot be written is E1505", function()
  local result = luna({ "graph", "-o", "/proc/nothing/graph.txt" })
  test.eq(result.code, 1)
  test.ok(result.stderr:find("E1505", 1, true), result.stderr)
end)

test("--sizes: own sizes and what removing a module saves, the native one from the cache", function()
  local out = ok({ "graph", "--sizes" })
  test.ok(out:find("own size", 1, true) and out:find("if removed", 1, true), out)
  test.ok(out:find("runtime (the Lua VM):", 1, true), out)
  local decoded = assert(json.decode(ok({ "graph", "--sizes", "--format", "json" })))
  local by = {}
  for _, node in ipairs(decoded.nodes) do by[node.id] = node end
  test.ok(by["@std.int64"].size > 1000, "the native object has a size")
  test.ok(by["src/main.lua"].saves >= by["greet"].saves)
  test.ok(by.util.saves == by.util.size) -- util is still required by main when greet goes
  assert(xml.decode(ok({ "graph", "--format", "treemap" })))
end)

test("--deps: the packages of Luna.lock, each with its version and modules", function()
  local lock = require("luna.cmd.deps.lock")
  local tree = "h1:" .. ("A"):rep(43) .. "="
  local value = {
    version = 1,
    packages = {
      ["github.com/a/x"] = {
        name = "github.com/a/x",
        version = "v1.0.0",
        commit = ("a"):rep(40),
        tree = tree,
        modules = { "x" },
        requires = { { name = "github.com/b/y", requirement = { text = "v0.2.0", kind = "exact" } } },
      },
      ["github.com/b/y"] = {
        name = "github.com/b/y",
        version = "v0.2.0",
        commit = ("b"):rep(40),
        tree = tree,
        modules = { "y" },
        requires = {},
      },
    },
  }
  local project = TMP .. "/deps"
  fs.write(project .. "/Luna.toml",
    '[package]\nname = "deps"\nversion = "0.1.0"\n\n[dependencies]\n"github.com/a/x" = "v1.0.0"\n',
    { parents = true })
  local text = lock.encode(value)
  fs.write(project .. "/Luna.lock", text)
  local result = luna({ "graph", "--deps" }, project)
  if result.code ~= 0 then error(result.stderr) end
  test.eq(result.stdout, table.concat({
    "deps",
    "└── github.com/a/x v1.0.0  modules: x",
    "    └── github.com/b/y v0.2.0  modules: y",
    "",
  }, "\n"))
  assert(json.decode(ok({ "graph", "--deps", "--format", "json" }, project)))
end)

test("luna doc adds a Module graph page with the SVG and the tree, linked to the modules' pages", function()
  fs.write(TMP .. "/plain/src/greet.lua",
    "-- Greetings.\nlocal util = require(\"util\")\nlocal tablex = require(\"@std.tablex\")\n"
    ..
    "local greet = {}\n\n--- Says hello.\n---@return string\nfunction greet.hello() return \"hello\" .. tostring(util) .. tostring(tablex) end\n\nreturn greet\n")
  local out = TMP .. "/site"
  local result = luna({ "doc", "-o", out }, TMP .. "/plain")
  test.eq({ result.code, result.stderr }, { 0, "" })
  local page = assert(fs.read(out .. "/modules.html"))
  test.ok(page:find("<svg", 1, true) and page:find("<pre", 1, true), "the picture and the tree")
  test.ok(page:find('href="greet.html"', 1, true), "links to the module's page")
  test.ok(assert(fs.read(out .. "/index.html")):find('href="modules.html"', 1, true), "linked from the nav")
end)
