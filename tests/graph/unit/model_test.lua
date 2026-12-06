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
  -- util and tablex are first met under greet, but main requires them too: one level down
  local cut = model.depth(graph, 1)
  test.eq(cut.order, graph.order)
  test.ok(not cut.nodes.greet.cut)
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

-- main requires a and b, a requires b: b is one level down from main by its shortest path
local function diamond()
  fs.write(TMP .. "/dia/main.lua", 'require("a")\nrequire("b")\n', { parents = true })
  fs.write(TMP .. "/dia/a.lua", 'require("b")\nrequire("c")\n')
  fs.write(TMP .. "/dia/b.lua", "return 1\n")
  fs.write(TMP .. "/dia/c.lua", 'require("d")\n')
  fs.write(TMP .. "/dia/d.lua", "return 1\n")
  return graph_of("dia/main.lua")
end

test("--depth counts the shortest path from the entry: a module the entry requires itself stays", function()
  local cut = model.depth(diamond(), 1)
  test.eq(cut.order, { "main.lua", "a", "b" })
  test.eq(model.depth(diamond(), 2).order, { "main.lua", "a", "b", "c" })
  test.eq(model.depth(diamond(), 3).order, { "main.lua", "a", "b", "c", "d" })
end)

test("a node that lost children is marked cut, and one that lost nothing is not", function()
  local cut = model.depth(diamond(), 1)
  test.ok(cut.nodes.a.cut, "a lost c")
  test.ok(not cut.nodes.b.cut)
  test.ok(not model.depth(diamond(), 3).nodes.d.cut)
end)

test("--focus is applied before --depth: the depth counts from the focused module, both ways", function()
  local graph = diamond()
  local focused = model.depth(model.focus(graph, "a"), 1)
  test.eq(focused.order, { "main.lua", "a", "b", "c" })
  test.ok(focused.nodes.c.cut, "c lost d below it")
  local up = model.depth(model.focus(graph, "d"), 1)
  test.eq(up.order, { "c", "d" })
  test.ok(up.nodes.c.cut_up, "c lost what uses it above")
  test.ok(not up.nodes.c.cut)
end)

test("names are shown without control characters or invalid UTF-8", function()
  test.eq(model.show("a\27[31mb\127"), "a\\x1b[31mb\\x7f")
  test.eq(model.show("a\255b"), "a\239\191\189b")
  test.eq(model.show("x\194\133y"), "x\\x85y")
  test.eq(model.show("é日本"), "é日本")
  test.eq(model.show("a\226\128\174b"), "a\\u{202e}b")
  test.eq(model.exact("a\255b"), "a\\xffb")
  test.eq(model.exact("ok"), "ok")
end)

test("a node has a display name that is unique and clean", function()
  fs.write(TMP .. "/ctl/main.lua", 'require("a\\27b")\nrequire("a\\1b")\n', { parents = true })
  fs.write(TMP .. "/ctl/a\27b.lua", "return 1\n")
  fs.write(TMP .. "/ctl/a\1b.lua", "return 1\n")
  local graph = graph_of("ctl/main.lua")
  test.eq(graph.nodes["a\27b"].display, "a\\x1bb")
  test.ok(graph.nodes["a\1b"].display ~= graph.nodes["a\27b"].display)
  for _, id in ipairs(graph.order) do test.ok(not graph.nodes[id].display:find("[%c]"), id) end
end)

test("an @std module with a native core is kind native, and so are its parts", function()
  fs.write(TMP .. "/j.lua", 'require("@std.json")\nrequire("@std.tablex")\n')
  local graph = graph_of("j.lua")
  test.eq(graph.nodes["@std.json"].kind, "native")
  test.eq(graph.nodes["@std.json.native"].kind, "native")
  test.eq(graph.nodes["@std.tablex"].kind, "std")
  test.eq(model.collapse(graph).nodes["@std.json"].kind, "native")
end)

test("a dependency's module is found by its place under the project's .luna/deps, not by a name in the path", function()
  fs.write(TMP .. "/dir.luna/deps/x.lua", "return 1\n", { parents = true })
  fs.write(TMP .. "/dir.luna/main.lua", 'require("x")\n')
  local program = assert(resolve.program(TMP .. "/dir.luna/main.lua", nil, nil, {
    modules = { x = TMP .. "/dir.luna/deps/x.lua" } }))
  test.eq(model.build(program).nodes.x.kind, "lua")
end)

test("modules the lock says belong to a package that is not fetched are nodes marked missing", function()
  fs.write(TMP .. "/miss/main.lua", 'require("gone")\nrequire("util")\n', { parents = true })
  fs.write(TMP .. "/miss/util.lua", "return 1\n")
  local lock = {
    packages = {
      ["github.com/x/y"] = {
        name = "github.com/x/y",
        version = "v1.0.0",
        modules = { "gone" },
        requires = {},
      },
    },
  }
  local program = assert(resolve.program(TMP .. "/miss/main.lua", nil, nil, { absent = { gone = true } }))
  local graph = model.build(program, { lock = lock })
  test.eq(graph.nodes.gone.kind, "dependency")
  test.ok(graph.nodes.gone.missing)
  test.eq(graph.nodes.gone.package, "github.com/x/y")
  test.ok(not graph.nodes.util.missing)
end)

test("a module in two packages belongs to the first by name, whatever the table's order", function()
  local lock = {
    packages = {
      ["github.com/z/z"] = { name = "github.com/z/z", version = "v1", modules = { "m" }, requires = {} },
      ["github.com/a/a"] = { name = "github.com/a/a", version = "v1", modules = { "m" }, requires = {} },
    },
  }
  test.eq(model.package_of(lock).m.name, "github.com/a/a")
end)
