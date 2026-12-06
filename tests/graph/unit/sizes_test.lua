-- luna.cmd.graph.sizes: the savings of removing a node count only what nothing else still requires.
local test = require("@std.test")
local model = require("luna.cmd.graph.model")
local sizes = require("luna.cmd.graph.sizes")

-- main -> a, b ; a -> c, d ; b -> c ; c -> e
local function sample()
  local graph = { version = 1, entry = "main", nodes = {}, order = {}, edges = {}, cycles = {}, warnings = {} }
  for _, id in ipairs({ "main", "a", "b", "c", "d", "e" }) do
    graph.nodes[id] = { id = id, kind = "lua" }
    graph.order[#graph.order + 1] = id
  end
  for _, edge in ipairs({ { "main", "a" }, { "main", "b" }, { "a", "c" }, { "a", "d" }, { "b", "c" }, { "c", "e" } }) do
    graph.edges[#graph.edges + 1] = { from = edge[1], to = edge[2], line = 1 }
  end
  return model.mark_cycles(graph)
end

test("removing a node saves its own size and what only it leads to", function()
  local graph = sample()
  sizes.apply(graph, { main = 1, a = 10, b = 20, c = 100, d = 1000, e = 10000 })
  test.eq(graph.nodes.a.saves, 10 + 1000) -- c stays: b still requires it
  test.eq(graph.nodes.b.saves, 20)
  test.eq(graph.nodes.c.saves, 100 + 10000)
  test.eq(graph.nodes.d.saves, 1000)
  test.eq(graph.nodes.e.saves, 10000)
  test.eq(graph.nodes.main.saves, graph.total)
  test.eq(graph.total, 11131)
end)

test("a module only a cycle requires is saved with the one that leads to it", function()
  local graph = sample()
  graph.edges[#graph.edges + 1] = { from = "e", to = "c", line = 2 }
  model.mark_cycles(graph)
  sizes.apply(graph, { main = 0, a = 1, b = 1, c = 1, d = 1, e = 1 })
  test.eq(graph.nodes.e.saves, 1)
  test.eq(graph.nodes.c.saves, 2)
end)

test("sizes as the reports print them", function()
  test.eq(sizes.text(812), "812 B")
  test.eq(sizes.text(14336), "14.0 KB")
  test.eq(sizes.text(1258291), "1.20 MB")
end)

test("collapsing @std adds what a hidden part holds to its module", function()
  local graph = { version = 1, entry = "main", nodes = {}, order = {}, edges = {}, cycles = {}, warnings = {} }
  for _, spec in ipairs({ { "main", "lua" }, { "@std.json", "std" }, { "@std.json.native", "native" } }) do
    graph.nodes[spec[1]] = { id = spec[1], kind = spec[2] }
    graph.order[#graph.order + 1] = spec[1]
  end
  graph.edges = { { from = "main", to = "@std.json", line = 1 }, { from = "@std.json", to = "@std.json.native", line = 1 } }
  model.mark_cycles(graph)
  sizes.apply(graph, { main = 10, ["@std.json"] = 100, ["@std.json.native"] = 5000 })
  local collapsed = model.collapse(graph)
  test.eq(collapsed.order, { "main", "@std.json" })
  test.eq(collapsed.nodes["@std.json"].own, 5100)
  test.eq(collapsed.nodes["@std.json"].saves, 5100)
  test.eq(collapsed.total, 5110)
end)
