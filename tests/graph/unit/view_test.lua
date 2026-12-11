-- The terminal views, DOT and JSON of luna graph, as snapshots on the fixtures (internals/specs/luna-graph.md).
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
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

-- The palette of the demo the user chose (luna-graph.md, "Colours"), at depth 16: SGR 94 project modules, 32
-- dependencies, 2 dim (@std, the tree's lines, repeats), 35 the native mark, 31 cycles, 1 bold, 33 warnings.
local SGR = {
  project = "\27[94m",
  dependency = "\27[32m",
  dim = "\27[2m",
  native = "\27[35m",
  red = "\27[31m",
  bold =
  "\27[1m",
}

local function plain_of(lines)
  local out = {}
  for i, line in ipairs(lines) do out[i] = require("@std.tty").strip(line) end
  return text(out)
end

test("colour: one colour per kind, dim lines, and the same text without it", function()
  local graph = model.collapse(graph_of("plain/src/main.lua"))
  local coloured = tree.lines(graph, { depth = 16, width = 80 })
  local out = text(coloured)
  test.ok(out:find(SGR.project .. "greet", 1, true), "project modules")
  test.ok(out:find(SGR.dim .. "@std.tablex", 1, true), "@std is dim")
  test.ok(out:find(SGR.dim .. "├── ", 1, true), "the tree's lines are dim")
  test.ok(out:find(SGR.native .. "◆", 1, true), "the native mark")
  test.ok(not out:find(SGR.red, 1, true), "no cycle, no red")
  test.eq(plain_of(coloured), text(tree.lines(graph, { depth = 0, width = 80 })))
  local grouped = tree.grouped(graph, { depth = 16, width = 80 })
  test.ok(text(grouped):find(SGR.bold .. "project", 1, true))
  test.eq(plain_of(grouped), text(tree.grouped(graph, { depth = 0, width = 80 })))
end)

test("colour: dependencies are green", function()
  local graph = model.collapse(graph_of("plain/src/main.lua"))
  graph.nodes.util.kind = "dependency"
  graph.nodes.util.package = "github.com/a/b"
  local out = text(tree.lines(graph, { depth = 16, width = 80 }))
  test.ok(out:find(SGR.dependency .. "util [github.com/a/b]", 1, true), out)
end)

test("colour: cycles are red, in the tree and in the list", function()
  local graph = graph_of("cycles/main.lua")
  local coloured = tree.lines(graph, { depth = 16, width = 80 })
  local out = text(coloured)
  test.ok(out:find(SGR.red .. "a" .. "\27[0m " .. SGR.red .. "↺", 1, true), "the closing edge")
  test.ok(out:find("\27[1;31m", 1, true), "the heading")
  test.ok(out:find(SGR.red .. "  a → b → a", 1, true), "the path")
  test.eq(plain_of(coloured), text(tree.lines(graph, { depth = 0, width = 80 })))
end)

test("colour: sizes are bold and keep their columns", function()
  local graph = sized(model.collapse(graph_of("plain/src/main.lua")))
  local coloured = tree.lines(graph, { depth = 16, width = 80, sizes = true })
  test.ok(text(coloured):find(SGR.bold, 1, true))
  test.eq(plain_of(coloured), text(tree.lines(graph, { depth = 0, width = 80, sizes = true })))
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

local tty = require("@std.tty")

local function chain(n)
  local graph = { version = 1, entry = "m1", nodes = {}, order = {}, edges = {}, cycles = {}, warnings = {} }
  for i = 1, n do
    local id = "module_" .. i
    graph.nodes[id] = { id = id, display = id, kind = "lua" }
    graph.order[i] = id
    if i > 1 then graph.edges[#graph.edges + 1] = { from = "module_" .. (i - 1), to = id, line = 1 } end
  end
  graph.entry = "module_1"
  return model.mark_cycles(graph)
end

test("a deep chain folds its indentation: every line fits the width, and the depth is shown", function()
  for _, width in ipairs({ 40, 60, 80 }) do
    local lines = tree.lines(chain(60), { depth = 0, width = width })
    for _, line in ipairs(lines) do test.ok(tty.width(line) <= width, ("%d: %s"):format(tty.width(line), line)) end
    test.ok(lines[#lines]:find("…(+", 1, true), lines[#lines])
    test.ok(lines[#lines]:find("module_60", 1, true), lines[#lines])
  end
end)

test("with --sizes the columns fit the width, deep or not", function()
  local graph = chain(30)
  local own = {}
  for _, id in ipairs(graph.order) do own[id] = 1234 end
  sizes.apply(graph, own, 1)
  for _, line in ipairs(tree.lines(graph, { depth = 0, width = 80, sizes = true })) do
    test.ok(tty.width(line) <= 80, line)
  end
end)

test("fit never fails without a width and cuts by display width", function()
  test.eq(tree.fit("abc", nil), "abc")
  test.eq(tree.fit(("é"):rep(100), 10), ("é"):rep(9) .. "…")
  test.eq(tree.fit("日本語日本語", 7), "日本語…")
  test.ok(#tree.lines(model.collapse(graph_of("plain/src/main.lua")), {}) > 0)
  test.ok(#tree.grouped(model.collapse(graph_of("plain/src/main.lua")), {}) > 0)
end)

test("if removed is never blank for a module that is shown, and the JSON says the same", function()
  local graph = sized(model.collapse(graph_of("plain/src/main.lua")))
  local lines = tree.lines(graph, { depth = 0, width = 80, sizes = true })
  local decoded = assert(json.decode(dot.json(graph)))
  for _, node in ipairs(decoded.nodes) do
    for _, line in ipairs(lines) do
      if line:find(node.id .. " ", 1, true) and not line:find("↑", 1, true) and line:find("KB") then
        test.ok(line:find(sizes.text(node.saves), 1, true), line)
      end
    end
  end
  for _, line in ipairs(lines) do
    if line:find("KB", 1, true) or line:find(" B ", 1, true) then
      local _, count = line:gsub("%d+%.?%d* K?B", "")
      test.ok(count >= 2 or line:find("^modules") or line:find("^runtime"), line)
    end
  end
end)

local function cyclic_chain()
  fs.write(TMP .. "/cc/main.lua", 'require("a")\n', { parents = true })
  fs.write(TMP .. "/cc/a.lua", 'require("b")\n')
  fs.write(TMP .. "/cc/b.lua", 'require("a")\nrequire("c")\n')
  fs.write(TMP .. "/cc/c.lua", "return 1\n")
  return graph_of("cc/main.lua")
end

test("--focus marks cycles on the used by side too, and a reference never ends in an ellipsis", function()
  local focused = model.focus(cyclic_chain(), "a")
  local out = text(tree.lines(focused, { depth = 0, width = 80 }))
  test.ok(out:find("↺", 1, true), out)
  local cut = model.depth(cyclic_chain(), 1)
  local plain = text(tree.lines(cut, { depth = 0, width = 80 }))
  test.ok(plain:find("a …", 1, true), plain)
  local deeper = text(tree.lines(model.depth(cyclic_chain(), 2), { depth = 0, width = 80 }))
  test.ok(deeper:find("a ↺", 1, true) and not deeper:find("↺ …", 1, true), deeper)
end)

test("a node that lost children is marked in every format", function()
  local cut = model.depth(cyclic_chain(), 1)
  test.ok(text(tree.lines(cut, { depth = 0, width = 80 })):find("a …", 1, true))
  test.ok(text(tree.grouped(cut, { depth = 0, width = 80 })):find("a …", 1, true))
  local decoded = assert(json.decode(dot.json(cut)))
  test.ok(decoded.nodes[2].truncated)
  test.ok(dot.encode(cut):find('"a" [label="a", color="#404040", truncated=true', 1, true), dot.encode(cut))
  test.ok(require("luna.cmd.graph.svg").render(cut, {}):find("a …", 1, true))
end)

test("generated modules are marked in the tree and the JSON; a missing dependency says so, with a hint", function()
  local graph = graph_of("plain/src/main.lua")
  graph.nodes.greet.generated = true
  graph.nodes.util.missing = true
  graph.nodes.util.kind = "dependency"
  graph.nodes.util.package = "github.com/a/b"
  local out = text(tree.lines(graph, { depth = 0, width = 100 }))
  test.ok(out:find("greet generated", 1, true), out)
  test.ok(out:find("util [github.com/a/b] not fetched", 1, true), out)
  test.ok(out:find("luna tidy", 1, true), out)
  local decoded = assert(json.decode(dot.json(graph)))
  test.ok(decoded.nodes[2].generated)
  test.ok(decoded.nodes[3].missing)
  test.ok(not decoded.nodes[1].generated)
end)

local function nasty()
  local id = "a\27[31mb\255\n\"c\\n"
  local graph = {
    version = 1,
    entry = "main",
    nodes = {},
    order = { "main", id },
    edges = {},
    cycles = {},
    warnings = { model.show("warn \27 here\255") },
  }
  graph.nodes.main = { id = "main", display = "main", kind = "lua" }
  graph.nodes[id] = { id = id, display = model.show(id), kind = "dependency", package = "github.com/a/b" }
  graph.edges[1] = { from = "main", to = id, line = 3 }
  return model.mark_cycles(graph), id
end

test("names with control characters or bad UTF-8 are clean in every format and exact in JSON", function()
  local graph, id = nasty()
  local views = {
    text(tree.lines(graph, { depth = 0, width = 80 })), text(tree.grouped(graph, { depth = 0, width = 80 })),
    dot.encode(graph), require("luna.cmd.graph.svg").render(graph, {}),
  }
  sized(graph)
  views[#views + 1] = require("luna.cmd.graph.treemap").render(graph, {})
  for i, view in ipairs(views) do
    test.ok(not view:find("[%z\1-\9\11-\31\127]"), "view " .. i)
    test.ok(require("@std.utf8").valid(view), "view " .. i)
  end
  local decoded = assert(json.decode(dot.json(graph)))
  test.eq(decoded.nodes[2].id, "a\27[31mb\\xff\n\"c\\n")
  test.ok(dot.encode(graph):find('label="a\\\\x1b[31mb', 1, true) ~= nil)
  assert(id)
end)

test("DOT: a label is the name and the package joined by a DOT line break, and a backslash survives", function()
  local graph = { version = 1, entry = "a\\nb", nodes = {}, order = { "a\\nb" }, edges = {}, cycles = {}, warnings = {} }
  graph.nodes["a\\nb"] = { id = "a\\nb", display = "a\\nb", kind = "dependency", package = 'github.com/a/"b' }
  local out = dot.encode(graph)
  test.ok(out:find('"a\\\\nb" [label="a\\\\nb\\n[github.com/a/\\"b]"', 1, true), out)
  test.eq(dot.quote('x"\\y\n'), '"x\\"\\\\y\\n"')
end)
