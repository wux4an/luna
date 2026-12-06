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

-- main requires a and b, a requires b and c, c requires d
local function diamond()
  fs.write(TMP .. "/dia/main.lua", 'require("a")\nrequire("b")\n', { parents = true })
  fs.write(TMP .. "/dia/a.lua", 'require("b")\nrequire("c")\n')
  fs.write(TMP .. "/dia/b.lua", "return 1\n")
  fs.write(TMP .. "/dia/c.lua", 'require("d")\n')
  fs.write(TMP .. "/dia/d.lua", "return 1\n")
  return TMP .. "/dia/main.lua"
end

test("--depth counts the shortest path: what the entry requires stays, and what lost children shows an ellipsis",
  function()
    local out = ok({ "graph", diamond(), "--depth", "1" }, TMP)
    test.eq(out, "main.lua\n├── a …\n│   └── b\n└── b ↑\n")
    local deeper = ok({ "graph", diamond(), "--depth", "2" }, TMP)
    test.ok(deeper:find("c …", 1, true) and not deeper:find("\nd", 1, true), deeper)
    local decoded = assert(json.decode(ok({ "graph", diamond(), "--depth", "1", "--format", "json" }, TMP)))
    test.ok(decoded.nodes[2].truncated and not decoded.nodes[3].truncated)
    test.ok(ok({ "graph", diamond(), "--depth", "1", "--format", "dot" }, TMP):find("truncated=true", 1, true))
    test.ok(ok({ "graph", diamond(), "--depth", "1", "--format", "grouped" }, TMP):find("a …", 1, true))
  end)

test("--focus is applied before --depth", function()
  local out = ok({ "graph", diamond(), "--focus", "a", "--depth", "1" }, TMP)
  test.ok(out:find("└── c …", 1, true) and not out:find("── d", 1, true), out)
end)

test("-o refuses the entry or a module of the program, through a link too (E1505)", function()
  local main = diamond()
  local before = assert(fs.read(main))
  local result = luna({ "graph", main, "-o", main }, TMP)
  test.eq(result.code, 1)
  test.ok(result.stderr:find("E1505", 1, true), result.stderr)
  assert(fs.symlink(TMP .. "/dia/b.lua", TMP .. "/dia/link.lua"))
  local linked = luna({ "graph", main, "-o", TMP .. "/dia/link.lua" }, TMP)
  test.eq(linked.code, 1)
  test.ok(linked.stderr:find("E1505", 1, true), linked.stderr)
  test.eq(assert(fs.read(main)), before)
  test.eq(assert(fs.read(TMP .. "/dia/b.lua")), "return 1\n")
end)

test("-t and -O need --sizes", function()
  for _, flag in ipairs({ { "-t", "linux/amd64" }, { "-O", "size" } }) do
    local result = luna({ "graph", flag[1], flag[2] })
    test.eq(result.code, 2, flag[1])
  end
  test.eq(luna({ "graph", "-O", "size", "--sizes" }).code, 0)
end)

test("names with control characters never reach the terminal raw, and the JSON stays valid", function()
  fs.write(TMP .. "/ctl/main.lua", 'require("a\\27[31mb")\n', { parents = true })
  fs.write(TMP .. "/ctl/a\27[31mb.lua", "return 1\n")
  for _, format in ipairs({ "tree", "grouped", "dot" }) do
    local out = ok({ "graph", TMP .. "/ctl/main.lua", "--format", format }, TMP)
    test.ok(not out:find("\27", 1, true), format)
    test.ok(out:find("\\x1b", 1, true), out)
  end
  local decoded = assert(json.decode(ok({ "graph", TMP .. "/ctl/main.lua", "--format", "json" }, TMP)))
  test.eq(decoded.nodes[2].id, "a\27[31mb")
end)

test("a deep chain fits the width of the terminal (COLUMNS) and folds its indentation", function()
  for i = 1, 40 do
    fs.write(("%s/deep/m%d.lua"):format(TMP, i), i < 40 and ('require("m%d")\n'):format(i + 1) or "return 1\n",
      { parents = true })
  end
  local result = assert(process.run({ LUNA, "graph", TMP .. "/deep/m1.lua" }, {
    cwd = TMP, env = { LUNA_CACHE_DIR = CACHE, COLUMNS = "50" }, clear_env = true }))
  test.eq(result.code, 0)
  local lines = 0
  for line in result.stdout:gmatch("[^\n]+") do
    lines = lines + 1
    test.ok(require("@std.tty").width(line) <= 50, line)
  end
  test.eq(lines, 40)
  test.ok(result.stdout:find("…(+", 1, true), result.stdout)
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

test("--sizes: a native module's kind is native in JSON, DOT and the tree, and removing never saves less than it adds",
  function()
    fs.write(TMP .. "/jn.lua", 'require("@std.json")\nrequire("@std.tablex")\n')
    local decoded = assert(json.decode(ok({ "graph", "--sizes", "--format", "json", TMP .. "/jn.lua" }, TMP)))
    local by = {}
    for _, node in ipairs(decoded.nodes) do
      by[node.id] = node
      test.ok(node.saves >= node.size, node.id)
    end
    test.eq(by["@std.json"].kind, "native")
    test.eq(by["@std.tablex"].kind, "std")
    test.ok(ok({ "graph", "--format", "dot", TMP .. "/jn.lua" }, TMP):find(
      '"@std.json" [label="@std.json", color="#8a8a8a", style=dashed',
      1, true))
    local out = ok({ "graph", "--sizes", TMP .. "/jn.lua" }, TMP)
    test.ok(out:find("@std.json ◆", 1, true))
    for line in out:gmatch("[^\n]+") do
      if line:find("@std.", 1, true) then test.ok(select(2, line:gsub("%d+%.?%d* K?B", "")) == 2, line) end
    end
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

local function package(name, version, modules, requires)
  local list = {}
  for i, dependency in ipairs(requires or {}) do
    list[i] = { name = dependency, requirement = { text = version, kind = "exact" } }
  end
  return {
    name = name,
    version = version,
    commit = ("a"):rep(40),
    tree = "h1:" .. ("A"):rep(43) .. "=",
    modules = modules,
    requires = list,
  }
end

local function deps_project(dir, dependencies, packages, source)
  local toml = '[package]\nname = "app"\nversion = "0.1.0"\n\n[dependencies]\n'
  for _, name in ipairs(dependencies) do toml = toml .. ('"%s" = "v1.0.0"\n'):format(name) end
  fs.write(dir .. "/Luna.toml", toml, { parents = true })
  fs.write(dir .. "/src/main.lua", source or 'require("x")\n', { parents = true })
  if packages then
    fs.write(dir .. "/Luna.lock", require("luna.cmd.deps.lock").encode({ version = 1, packages = packages }))
  end
  return dir
end

test("--deps without a Luna.lock points at luna tidy (E1506), not at 'no dependencies'", function()
  local dir = deps_project(TMP .. "/nolock", { "github.com/a/x" })
  local result = luna({ "graph", "--deps" }, dir)
  test.eq(result.code, 1)
  test.ok(result.stderr:find("E1506", 1, true) and result.stderr:find("luna tidy", 1, true), result.stderr)
  local none = deps_project(TMP .. "/nodeps", {})
  test.ok(ok({ "graph", "--deps" }, none):find("no dependencies", 1, true))
end)

test("--deps marks a package the lock does not have and a package cycle, in a fixed order", function()
  local a, b = "github.com/a/x", "github.com/b/y"
  local dir = deps_project(TMP .. "/cyc", { b, a, "github.com/c/z" }, {
    [a] = package(a, "v1.0.0", { "x" }, { b }),
    [b] = package(b, "v1.0.0", { "y" }, { a }),
  })
  local out = ok({ "graph", "--deps" }, dir)
  test.eq(out, table.concat({
    "app",
    "├── github.com/a/x v1.0.0  modules: x",
    "│   └── github.com/b/y v1.0.0  modules: y",
    "│       └── github.com/a/x v1.0.0 ↺",
    "├── github.com/b/y v1.0.0 ↑",
    "└── github.com/c/z (not in Luna.lock)",
    "",
  }, "\n"))
  local dotted = ok({ "graph", "--deps", "--format", "dot" }, dir)
  test.ok(
    dotted:find('"app" -> "github.com/a/x";', 1, true) and dotted:find('"github.com/a/x" -> "github.com/b/y";', 1, true),
    dotted)
  local decoded = assert(json.decode(ok({ "graph", "--deps", "--format", "json" }, dir)))
  test.eq(decoded.unlocked, { "github.com/c/z" })
end)

test("a dependency that is not fetched is a node marked so, with a hint; nothing is fetched or written", function()
  local x = "github.com/a/x"
  local dir = deps_project(TMP .. "/unfetched", { x }, { [x] = package(x, "v1.0.0", { "x" }) })
  local out = ok({ "graph" }, dir)
  test.eq(out, table.concat({
    "src/main.lua",
    "└── x [github.com/a/x] not fetched",
    "",
    "some dependencies are not fetched: luna tidy fetches them",
    "",
  }, "\n"))
  test.ok(not fs.exists(dir .. "/.luna"), "luna graph made .luna")
  local decoded = assert(json.decode(ok({ "graph", "--format", "json" }, dir)))
  test.ok(decoded.nodes[2].missing)
  test.eq(decoded.nodes[2].package, x)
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
