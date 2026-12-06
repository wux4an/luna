-- luna.cmd.graph.layout, svg and treemap: no two boxes overlap, edges go down (or right) except the ones that
-- close a cycle, the same input gives the same output, and the images are valid XML.
local fs = require("@std.fs")
local test = require("@std.test")
local xml = require("@std.xml")
local resolve = require("luna.cmd.build.resolve")
local layout = require("luna.cmd.graph.layout")
local model = require("luna.cmd.graph.model")
local sizes = require("luna.cmd.graph.sizes")
local svg = require("luna.cmd.graph.svg")
local treemap = require("luna.cmd.graph.treemap")

local TMP = assert(fs.temp_dir({ prefix = "luna-graph-layout-" }))
assert(fs.copy("tests/graph/fixtures", TMP, { recursive = true, overwrite = true }))
fs.write(TMP .. "/big.lua", 'require("@std.http.server")\nrequire("@std.http.client")\nrequire("@std.sqlite")\n')
test.after_all(function() fs.remove(TMP, { recursive = true }) end)

local function graph_of(entry)
  return model.build(assert(resolve.program(TMP .. "/" .. entry)))
end

local GRAPHS = {
  { "plain", function() return model.collapse(graph_of("plain/src/main.lua")) end },
  { "cycles", function() return graph_of("cycles/main.lua") end },
  { "big", function() return graph_of("big.lua") end },
}
local MODES = { "down", "right", "radial" }
local STYLES = { "box", "dot" }

local function overlap(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

for _, case in ipairs(GRAPHS) do
  for _, mode in ipairs(MODES) do
    for _, style in ipairs(STYLES) do
      test(("%s, %s, %s: no overlaps, inside the page, edges go on except cycle closers"):format(case[1], mode, style),
        function()
          local graph = case[2]()
          local placed = layout.compute(graph, { layout = mode, style = style })
          local ids = graph.order
          for i = 1, #ids do
            local a = placed.nodes[ids[i]]
            test.ok(a.x >= 0 and a.y >= 0 and a.x + a.w <= placed.width and a.y + a.h <= placed.height,
              ids[i] .. " is outside the page")
            for j = i + 1, #ids do
              test.ok(not overlap(a, placed.nodes[ids[j]]), ids[i] .. " overlaps " .. ids[j])
            end
          end
          for _, edge in ipairs(placed.edges) do
            if not edge.cycle and mode ~= "radial" then
              local first, last = edge.points[1], edge.points[#edge.points]
              if mode == "down" then
                test.ok(last[2] > first[2], ("%s -> %s does not go down"):format(edge.from, edge.to))
              else
                test.ok(last[1] > first[1], ("%s -> %s does not go right"):format(edge.from, edge.to))
              end
            end
          end
          test.eq(#placed.edges, #graph.edges)
        end)
    end
  end
end

test("the layers are the longest path from the entry", function()
  local placed = layout.compute(graph_of("plain/src/main.lua"), { layout = "down" })
  test.eq(placed.nodes["src/main.lua"].layer, 0)
  test.eq(placed.nodes.greet.layer, 1)
  test.eq(placed.nodes.util.layer, 2) -- main requires it too, but greet is deeper
end)

test("the same graph gives the same layout and the same bytes", function()
  for _, mode in ipairs(MODES) do
    local one = svg.render(graph_of("big.lua"), { layout = mode })
    local two = svg.render(graph_of("big.lua"), { layout = mode })
    test.eq(one, two)
  end
end)

test("the entry is in the middle of a radial layout", function()
  local placed = layout.compute(graph_of("plain/src/main.lua"), { layout = "radial" })
  local entry = placed.nodes["src/main.lua"]
  local cx, cy = entry.x + entry.w / 2, entry.y + entry.h / 2
  for id, box in pairs(placed.nodes) do
    if id ~= "src/main.lua" then
      test.ok(math.abs(box.x + box.w / 2 - cx) + math.abs(box.y + box.h / 2 - cy) > 20, id)
    end
  end
end)

test("label widths come from the advance table", function()
  test.eq(layout.text_width(""), 0)
  test.eq(layout.text_width("abcd"), 4 * 600 * layout.FONT_SIZE / 1000)
  test.ok(layout.text_width("日本") > layout.text_width("ab"))
end)

local function find(node, name, out)
  out = out or {}
  if type(node) == "table" then
    if node.tag == name or node.name == name then out[#out + 1] = node end
    for _, child in ipairs(node) do find(child, name, out) end
    for _, child in ipairs(node.children or {}) do find(child, name, out) end
  end
  return out
end

for _, mode in ipairs(MODES) do
  for _, style in ipairs(STYLES) do
    test(("the SVG (%s, %s) is valid XML with a title per node and no scripts"):format(mode, style), function()
      local graph = graph_of("cycles/main.lua")
      local text = svg.render(graph, { layout = mode, style = style, href = function(id) return id .. ".html" end })
      assert(xml.decode(text))
      test.ok(not text:find("<script", 1, true))
      local titles = select(2, text:gsub("<title>", ""))
      test.ok(titles >= #graph.order + 1 + #graph.edges)
      test.ok(text:find("prefers-color-scheme: dark", 1, true))
      for _, id in ipairs(graph.order) do test.ok(text:find(">" .. id .. "</text>", 1, true), id) end
    end)
  end
end

test("names with markup are escaped", function()
  local graph = {
    version = 1,
    entry = "a<b>&",
    nodes = { ["a<b>&"] = { id = "a<b>&", kind = "lua" } },
    order = { "a<b>&" },
    edges = {},
    cycles = {},
    warnings = {},
  }
  assert(xml.decode(svg.render(graph, {})))
end)

test("the treemap: valid XML, areas follow the sizes, no cell overlaps another", function()
  local graph = graph_of("plain/src/main.lua")
  local own = {}
  for i, id in ipairs(graph.order) do own[id] = 100 * i * i end
  sizes.apply(graph, own, 1)
  local text = treemap.render(graph, { width = 600, height = 400 })
  assert(xml.decode(text))
  local rects = {}
  for g in text:gmatch('<g class="lg%-node.-</g>') do
    local id = g:match("<title>(.-) ")
    local x, y, w, h = g:match('<rect class="lg%-box" x="([%d.]+)" y="([%d.]+)" width="([%d.]+)" height="([%d.]+)"')
    rects[#rects + 1] = { id = id, x = tonumber(x), y = tonumber(y), w = tonumber(w), h = tonumber(h) }
  end
  test.eq(#rects, #graph.order)
  local total, area = 0, 0
  for i, rect in ipairs(rects) do
    area = area + (rect.w + 2) * (rect.h + 2)
    for j = i + 1, #rects do test.ok(not overlap(rect, rects[j]), rect.id .. " overlaps " .. rects[j].id) end
  end
  test.ok(math.abs(area - 600 * 400) < 600 * 400 * 0.01, area)
  -- the biggest module has the biggest cell
  table.sort(rects, function(a, b) return a.w * a.h > b.w * b.h end)
  test.eq(rects[1].id, graph.order[#graph.order])
  assert(total == 0)
end)

test("the treemap of nothing is an empty, valid image", function()
  local graph = {
    version = 1,
    entry = "a",
    nodes = { a = { id = "a", kind = "lua", own = 0 } },
    order = { "a" },
    edges = {},
    cycles = {},
    warnings = {},
  }
  assert(xml.decode(treemap.render(graph, {})))
end)
