-- luna.cmd.graph.model: the graph of a program from resolve's edges, cycles, --std's collapse, --focus,
-- --depth and the packages of a lock (internals/specs/luna-graph.md).
local fs = require("@std.fs")
local test = require("@std.test")
local resolve = require("luna.cmd.build.resolve")
local model = require("luna.cmd.graph.model")

-- Copies outside the repository, so that the root of the chunknames is the copy's.
local TMP = assert(fs.temp_dir({ prefix = "luna-graph-" }))
assert(fs.copy("tests/graph/fixtures", TMP, { recursive = true, overwrite = true }))
test.after_all(function() fs.remove(TMP, { recursive = true }) end)

local function graph_of(entry)
  return model.build(assert(resolve.program(TMP .. "/" .. entry)))
end

local function edges_of(graph)
  local out = {}
  for _, edge in ipairs(graph.edges) do
    out[#out + 1] = ("%s>%s:%d%s"):format(edge.from, edge.to, edge.line,
      edge.cycle and "!" or "")
  end
  return out
end

test("edges are the literal requires in order, with their lines; @std names are canonical", function()
  local graph = graph_of("plain/src/main.lua")
  test.eq(graph.entry, "src/main.lua")
  test.eq(graph.order, { "src/main.lua", "greet", "util", "@std.tablex", "@std.int64" })
  test.eq(edges_of(graph), {
    "src/main.lua>greet:1", "greet>util:1", "greet>@std.tablex:2", "src/main.lua>util:2",
    "src/main.lua>@std.tablex:3", "src/main.lua>@std.int64:4",
  })
end)

test("kinds: lua, std (Lua), native (C)", function()
  local graph = graph_of("plain/src/main.lua")
  test.eq(graph.nodes.greet.kind, "lua")
  test.eq(graph.nodes["@std.tablex"].kind, "std")
  test.eq(graph.nodes["@std.int64"].kind, "native")
  test.eq(graph.nodes.greet.path, "src/greet.lua")
end)

test("a module required twice by one file is one edge", function()
  fs.write(TMP .. "/twice.lua", 'require("util")\nrequire("util")\n')
  fs.write(TMP .. "/util.lua", "return 1\n")
  local graph = graph_of("twice.lua")
  test.eq(edges_of(graph), { "twice.lua>util:1" })
end)

test("a cycle of two modules: the edge that closes it, and its path", function()
  local graph = graph_of("cycles/main.lua")
  test.eq(graph.cycles[1], { "a", "b", "a" })
  test.eq(graph.cycles[2], { "c", "d", "e", "c" })
  test.eq(#graph.cycles, 2)
  local closing = {}
  for _, edge in ipairs(graph.edges) do
    if edge.cycle then closing[#closing + 1] = edge.from .. ">" .. edge.to end
  end
  test.eq(closing, { "b>a", "e>c" })
end)

test("a graph without cycles has none", function()
  test.eq(graph_of("plain/src/main.lua").cycles, {})
end)

test("--std off keeps the @std modules the program requires and marks the native ones", function()
  local graph = model.collapse(graph_of("plain/src/main.lua"))
  test.eq(graph.order, { "src/main.lua", "greet", "util", "@std.tablex", "@std.int64" })
  test.ok(graph.nodes["@std.int64"].kind == "native")
end)

test("a std module with a native core: the core is hidden until --std, the module is marked", function()
  fs.write(TMP .. "/j.lua", 'require("@std.json")\n')
  local full = graph_of("j.lua")
  test.ok(full.nodes["@std.json.native"], "the core is a node")
  local collapsed = model.collapse(full)
  test.eq(collapsed.order, { "j.lua", "@std.json" })
  test.ok(collapsed.nodes["@std.json"].native)
end)

test("--focus keeps what a module depends on and what depends on it", function()
  local graph = graph_of("plain/src/main.lua")
  local focus = model.focus(graph, "greet")
  test.eq(focus.order, { "src/main.lua", "greet", "util", "@std.tablex" })
  test.eq(focus.focus, "greet")
  local users, uses = model.relations(graph, "greet")
  test.eq(users, { "src/main.lua" })
  test.eq(uses, { "util", "@std.tablex" })
  test.eq(model.focus(graph, "@std.int64").order, { "src/main.lua", "@std.int64" })
end)

test("find takes ids, std.x, files and names without .lua", function()
  local graph = graph_of("plain/src/main.lua")
  test.eq(model.find(graph, "greet"), "greet")
  test.eq(model.find(graph, "std.tablex"), "@std.tablex")
  test.eq(model.find(graph, "src/greet.lua"), "greet")
  test.eq(model.find(graph, "src/main"), "src/main.lua")
  test.eq(model.find(graph, "nothing"), nil)
end)

test("--depth cuts the tree of first requires and marks what lost its children", function()
  local graph = graph_of("plain/src/main.lua")
  -- util and tablex are first met under greet, two levels down
  local cut = model.depth(graph, 1)
  test.eq(cut.order, { "src/main.lua", "greet", "@std.int64" })
  test.ok(cut.nodes.greet.cut)
  test.ok(not cut.nodes["@std.int64"].cut)
  local one = model.depth(graph, 0)
  test.eq(one.order, { "src/main.lua" })
  test.ok(one.nodes["src/main.lua"].cut)
  test.eq(model.depth(graph, 2).order, graph.order)
end)

test("a non literal require is a warning of the graph", function()
  fs.write(TMP .. "/dyn.lua", 'local n = "x"\nrequire(n)\n')
  local graph = graph_of("dyn.lua")
  test.eq(#graph.warnings, 1)
  test.ok(graph.warnings[1]:find("dyn.lua:2", 1, true))
end)

test("packages: the lock as a tree, the modules each provides", function()
  local lock = {
    packages = {
      ["github.com/a/x"] = {
        name = "github.com/a/x",
        version = "v1.0.0",
        modules = { "x", "x.util" },
        requires = { { name = "github.com/b/y" } },
      },
      ["github.com/b/y"] = { name = "github.com/b/y", version = "v0.2.0", modules = { "y" }, requires = {} },
    },
  }
  local view = model.packages(lock)
  test.eq(view.roots, { "github.com/a/x" })
  test.eq(view.packages["github.com/a/x"].requires, { "github.com/b/y" })
  test.eq(view.packages["github.com/b/y"].version, "v0.2.0")
  test.eq(model.packages(lock, { "github.com/b/y" }).roots, { "github.com/b/y" })
end)

test("a dependency's module carries its package", function()
  fs.write(TMP .. "/app/Luna.toml", '[package]\nname = "app"\nversion = "0.1.0"\n', { parents = true })
  fs.write(TMP .. "/app/main.lua", 'require("dep")\n')
  fs.write(TMP .. "/app/.luna/deps/github.com%x%y/dep.lua", "return 1\n", { parents = true })
  local program = assert(resolve.program(TMP .. "/app/main.lua", nil, nil, {
    modules = { dep = TMP .. "/app/.luna/deps/github.com%x%y/dep.lua" } }))
  local lock = {
    packages = {
      ["github.com/x/y"] = {
        name = "github.com/x/y",
        version = "v1.2.0",
        modules = { "dep" },
        requires = {},
      },
    },
  }
  local graph = model.build(program, { lock = lock })
  test.eq(graph.nodes.dep.kind, "dependency")
  test.eq(graph.nodes.dep.package, "github.com/x/y")
  test.eq(graph.nodes.dep.version, "v1.2.0")
end)
