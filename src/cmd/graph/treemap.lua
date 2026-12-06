-- `luna graph --format treemap` (internals/specs/luna-graph.md): the modules as rectangles whose area is
-- what each adds to a binary, squarified, coloured by kind. Same file rules as the graph's SVG.
local utf8 = require("@std.utf8")
local model = require("luna.cmd.graph.model")
local sizes = require("luna.cmd.graph.sizes")
local svg = require("luna.cmd.graph.svg")
local t = require("luna.cmd.lib.i18n")

local treemap = {}

-- Squarified layout (Bruls, Huizing and van Wijk): rows of rectangles along the shorter side.
local function squarify(items, x, y, w, h, out)
  local total = 0
  for _, item in ipairs(items) do total = total + item.value end
  if total <= 0 then return end
  local scale = (w * h) / total
  local rest = {}
  for i, item in ipairs(items) do rest[i] = { item = item, area = item.value * scale } end
  local function worst(row, side, sum)
    local low, high = math.huge, 0
    for _, entry in ipairs(row) do
      low, high = math.min(low, entry.area), math.max(high, entry.area)
    end
    return math.max(side * side * high / (sum * sum), (sum * sum) / (side * side * low))
  end
  local i = 1
  while i <= #rest do
    local side = math.min(w, h)
    local row, sum = {}, 0
    local score = math.huge
    while i <= #rest do
      local candidate = { unpack(row) }
      candidate[#candidate + 1] = rest[i]
      local candidate_sum = sum + rest[i].area
      local next_score = worst(candidate, side, candidate_sum)
      if #row > 0 and next_score > score then break end
      row, sum, score = candidate, candidate_sum, next_score
      i = i + 1
    end
    local thickness = sum / side
    local offset = 0
    for _, entry in ipairs(row) do
      local length = entry.area / thickness
      if w >= h then
        out[#out + 1] = { item = entry.item, x = x, y = y + offset, w = thickness, h = length }
      else
        out[#out + 1] = { item = entry.item, x = x + offset, y = y, w = length, h = thickness }
      end
      offset = offset + length
    end
    if w >= h then
      x, w = x + thickness, w - thickness
    else
      y, h = y + thickness, h - thickness
    end
  end
end

---The treemap as SVG text.
---@param graph table nodes with `own`
---@param opts? {width?: integer, height?: integer, href?: fun(id: string): string?}
---@return string
function treemap.render(graph, opts)
  opts = opts or {}
  local width, height = opts.width or 960, opts.height or 600
  local items = {}
  for i, id in ipairs(graph.order) do
    local node = graph.nodes[id]
    if (node.own or 0) > 0 then items[#items + 1] = { id = id, node = node, value = node.own, order = i } end
  end
  table.sort(items, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return a.order < b.order
  end)
  local cells = {}
  squarify(items, 0, 0, width, height, cells)
  local out = {
    ('<svg xmlns="http://www.w3.org/2000/svg" class="lg" viewBox="0 0 %d %d" width="%d" height="%d" role="img">')
      :format(width, height, width, height),
    "<title>" .. svg.escape(t("what each module adds to a binary")) .. "</title>",
    "<style>" .. svg.style() .. "</style>",
  }
  for _, cell in ipairs(cells) do
    local node = cell.item.node
    local href = opts.href and opts.href(cell.item.id)
    local body = {
      ('<g class="lg-node lg-%s"><title>%s</title>'):format(node.kind, svg.escape(svg.tooltip(node))),
      ('<rect class="lg-box" %s x="%s" y="%s" width="%s" height="%s"/>'):format(svg.attr.box,
        svg.number(cell.x + 1), svg.number(cell.y + 1), svg.number(math.max(cell.w - 2, 0)),
        svg.number(math.max(cell.h - 2, 0))),
      ('<rect class="lg-stripe-%s" %s x="%s" y="%s" width="%s" height="3"/>'):format(node.kind, svg.fill(node.kind),
        svg.number(cell.x + 1), svg.number(cell.y + 1), svg.number(math.max(cell.w - 2, 0))),
    }
    -- a label only where it fits
    local label = node.display or model.show(cell.item.id)
    if cell.w > 60 and cell.h > 34 then
      local chars = math.max(math.floor((cell.w - 12) / 7.8), 1)
      label = utf8.truncate(label, chars, "…") or label -- on a character boundary, by columns
      body[#body + 1] = ('<text %s x="%s" y="%s">%s</text>'):format(svg.text_attr(node.kind), svg.number(cell.x + 8),
        svg.number(cell.y + 22), svg.escape(label))
      body[#body + 1] = ('<text class="lg-size" %s x="%s" y="%s">%s</text>'):format(svg.attr.size,
        svg.number(cell.x + 8), svg.number(cell.y + 36), svg.escape(sizes.text(node.own)))
    end
    body[#body + 1] = "</g>"
    local text = table.concat(body)
    if href then text = ('<a href="%s">%s</a>'):format(svg.escape(href), text) end
    out[#out + 1] = text
  end
  out[#out + 1] = "</svg>"
  return table.concat(out, "\n") .. "\n"
end

return treemap
