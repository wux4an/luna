-- The terminal views, DOT and JSON of luna graph, as snapshots on the fixtures (internals/specs/luna-graph.md).
local fs = require("@std.fs")
local json = require("@std.json")
local test = require("@std.test")
local resolve = require("luna.cmd.build.resolve")
local dot = require("luna.cmd.graph.dot")
local model = require("luna.cmd.graph.model")
local sizes = require("luna.cmd.graph.sizes")
local tree = require("luna.cmd.graph.tree")

local TMP = assert(fs.temp_dir({ prefix = "luna-graph-view-" }))
assert(fs.copy("tests/graph/fixtures", TMP, { recursive = true, overwrite = true }))
test.after_all(function() fs.remove(TMP, { recursive = true }) end)

local function graph_of(entry)
  return model.build(assert(resolve.program(TMP .. "/" .. entry)))
end

local function text(lines) return table.concat(lines, "\n") .. "\n" end

local function sized(graph)
  local own = {}
  for i, id in ipairs(graph.order) do own[id] = 1000 * i end
  sizes.apply(graph, own, 90000)
  return graph
end

test("the tree: each module under the first that required it, repeats with an arrow", function()
  test.snapshot(text(tree.lines(model.collapse(graph_of("plain/src/main.lua")), { depth = 0, width = 80 })), "tree")
end)

test("a cycle is drawn with a loop and listed with its path", function()
  local lines = tree.lines(graph_of("cycles/main.lua"), { depth = 0, width = 80 })
  test.snapshot(text(lines), "cycles")
  test.ok(text(lines):find("a → b → a", 1, true))
end)

test("the tree with sizes: aligned columns, own and what removing it saves", function()
  local graph = sized(model.collapse(graph_of("plain/src/main.lua")))
  test.snapshot(text(tree.lines(graph, { depth = 0, width = 80, sizes = true })), "sizes")
end)

test("the grouped view: the project, then @std, with who uses them", function()
  test.snapshot(text(tree.grouped(model.collapse(graph_of("plain/src/main.lua")), { depth = 0, width = 80 })), "grouped")
end)

test("--focus: used by above, depends on below", function()
  local graph = model.focus(model.collapse(graph_of("plain/src/main.lua")), "greet")
  local out = text(tree.lines(graph, { depth = 0, width = 80 }))
  test.snapshot(out, "focus")
  test.ok(out:find("used by", 1, true) < out:find("depends on", 1, true))
  test.ok(not out:find("requires", 1, true) and not out:find("required by", 1, true))
end)

test("a tree fits the terminal's width", function()
  for _, line in ipairs(tree.lines(model.collapse(graph_of("plain/src/main.lua")), { depth = 0, width = 30 })) do
    test.ok(require("@std.tty").width(line) <= 30, line)
  end
end)

test("colour: dependencies and @std are painted for a depth, nothing for 0", function()
  local graph = model.collapse(graph_of("plain/src/main.lua"))
  test.ok(not text(tree.lines(graph, { depth = 0 })):find("\27", 1, true))
  test.ok(text(tree.lines(graph, { depth = 16 })):find("\27[2m", 1, true))
end)

test("DOT", function()
  test.snapshot(dot.encode(model.collapse(graph_of("plain/src/main.lua"))), "dot")
  test.snapshot(dot.encode(graph_of("cycles/main.lua")), "dot cycles")
end)

test("JSON: a version, nodes with kind and path, edges with the line, cycles", function()
  local out = dot.json(model.collapse(graph_of("plain/src/main.lua")))
  test.snapshot(out, "json")
  local decoded = assert(json.decode(out))
  test.eq(decoded.version, 1)
  test.eq(decoded.entry, "src/main.lua")
  test.eq(decoded.nodes[1].kind, "lua")
  test.eq(decoded.edges[1], { from = "src/main.lua", to = "greet", line = 1 })
  test.eq(#json.decode(dot.json(graph_of("cycles/main.lua"))).cycles, 2)
end)

test("the same graph gives the same bytes", function()
  test.eq(dot.json(graph_of("plain/src/main.lua")), dot.json(graph_of("plain/src/main.lua")))
  test.eq(dot.encode(graph_of("plain/src/main.lua")), dot.encode(graph_of("plain/src/main.lua")))
end)
