-- `luna graph --format svg` (internals/specs/luna-graph.md): the graph drawn by luna, no Graphviz and no
-- host program. Self-contained and without scripts: every node is a `<g>` with a `<title>` (hovering shows
-- the path and the size), the colours are luna doc's site's greys and one accent, dark and light from
-- `prefers-color-scheme`, the font its code font.
local layout = require("luna.cmd.graph.layout")
local model = require("luna.cmd.graph.model")
local sizes = require("luna.cmd.graph.sizes")
local t = require("luna.cmd.lib.i18n")

local svg = {}

---@param text string
---@return string
function svg.escape(text)
  return (text:gsub("[&<>\"]", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end

local escape = svg.escape

-- The colours: luna doc's eight greys and one accent. Every element carries the light ones as presentation
-- attributes, so a viewer that reads no CSS (Inkscape, ImageMagick, an image library) draws it right; the
-- stylesheet holds only what changes in the dark theme.
local LIGHT = {
  fg = "#0d0d0d",
  muted = "#6b6b6b",
  line = "#8c8c8c",
  box = "#f3f3f3",
  edge = "#c4c4c4",
  accent = "#1a5fb4",
  lua = "#0d0d0d",
  dependency = "#5a5a5a",
  std = "#a3a3a3",
  native = "#a3a3a3",
}
local DARK = {
  fg = "#f3f3f3",
  muted = "#a3a3a3",
  line = "#6b6b6b",
  box = "#1c1c1c",
  edge = "#404040",
  accent = "#6ea8fe",
  lua = "#f3f3f3",
  dependency = "#a3a3a3",
  std = "#5a5a5a",
  native = "#5a5a5a",
}
svg.LIGHT = LIGHT
local FONT = "'JetBrains Mono', ui-monospace, Menlo, Consolas, monospace"

---The presentation attributes of each part of the picture (the light theme).
svg.attr = {
  text = ('font-family="%s" font-size="13" fill="%s"'):format(FONT, LIGHT.fg),
  muted_text = ('font-family="%s" font-size="13" fill="%s"'):format(FONT, LIGHT.muted),
  size = ('font-family="%s" font-size="11" fill="%s"'):format(FONT, LIGHT.muted),
  edge = ('fill="none" stroke="%s" stroke-width="1.2"'):format(LIGHT.line),
  cycle = ('fill="none" stroke="%s" stroke-width="1.2" stroke-dasharray="5 3"'):format(LIGHT.accent),
  arrow = ('fill="%s"'):format(LIGHT.line),
  arrow_cycle = ('fill="%s"'):format(LIGHT.accent),
  box = ('fill="%s" stroke="%s" stroke-width="1"'):format(LIGHT.box, LIGHT.edge),
  box_cycle = ('fill="%s" stroke="%s" stroke-width="1"'):format(LIGHT.box, LIGHT.accent),
}

---The fill of the stripe or the dot of a kind.
---@param kind string
---@return string
function svg.fill(kind)
  return ('fill="%s"'):format(LIGHT[kind] or LIGHT.lua)
end

---The text attributes of a node of a kind (@std's and natives' names are muted).
---@param kind string
---@return string
function svg.text_attr(kind)
  return (kind == "std" or kind == "native") and svg.attr.muted_text or svg.attr.text
end

local function dark_rules(prefix, indent)
  local c = DARK
  return table.concat({
    ("%s text { fill: %s; }"):format(prefix, c.fg),
    ("%s .lg-edge { stroke: %s; }"):format(prefix, c.line),
    ("%s .lg-cycle { stroke: %s; }"):format(prefix, c.accent),
    ("%s .lg-arrow { fill: %s; }"):format(prefix, c.line),
    ("%s .lg-arrow-cycle { fill: %s; }"):format(prefix, c.accent),
    ("%s .lg-box { fill: %s; stroke: %s; }"):format(prefix, c.box, c.edge),
    ("%s .lg-in-cycle .lg-box { stroke: %s; }"):format(prefix, c.accent),
    ("%s .lg-stripe-lua, %s .lg-dot-lua { fill: %s; }"):format(prefix, prefix, c.lua),
    ("%s .lg-stripe-dependency, %s .lg-dot-dependency { fill: %s; }"):format(prefix, prefix, c.dependency),
    ("%s .lg-stripe-std, %s .lg-dot-std { fill: %s; }"):format(prefix, prefix, c.std),
    ("%s .lg-stripe-native, %s .lg-dot-native { fill: %s; }"):format(prefix, prefix, c.native),
    ("%s .lg-std text, %s .lg-native text, %s .lg-size { fill: %s; }"):format(prefix, prefix, prefix, c.muted),
  }, "\n" .. indent)
end

---The style block both images share (classes start with `lg-`, so the SVG can sit inside a page): only the
---dark theme's colours, for `prefers-color-scheme` and the site's `data-theme`; the light ones are
---attributes of the elements.
---@return string
function svg.style()
  return table.concat({
    "@media (prefers-color-scheme: dark) {",
    "  " .. dark_rules(':root:not([data-theme="light"]) .lg', "  "),
    -- the file opened by itself: the root element is the picture (`.lg`), not something inside it
    "  " .. dark_rules(':root.lg:not([data-theme="light"])', "  "),
    "}",
    dark_rules(':root[data-theme="dark"] .lg', ""),
    ".lg a:hover text { text-decoration: underline; }",
  }, "\n")
end

local function number(n)
  local text = ("%.1f"):format(n)
  return (text:gsub("%.0$", ""))
end
svg.number = number

local function path_of(edge, mode)
  local p = edge.points
  local out = { ("M%s %s"):format(number(p[1][1]), number(p[1][2])) }
  if edge.cycle and mode ~= "radial" then
    local a, b = p[1], p[#p]
    local bulge = 70
    out[#out + 1] = ("C%s %s %s %s %s %s"):format(number(a[1] + bulge), number(a[2] + 40), number(b[1] + bulge),
      number(b[2] - 40), number(b[1]), number(b[2]))
  elseif mode == "radial" then
    for i = 2, #p do out[#out + 1] = ("L%s %s"):format(number(p[i][1]), number(p[i][2])) end
  else
    for i = 2, #p do
      local a, b = p[i - 1], p[i]
      if mode == "right" then
        local mid = (a[1] + b[1]) / 2
        out[#out + 1] = ("C%s %s %s %s %s %s"):format(number(mid), number(a[2]), number(mid), number(b[2]),
          number(b[1]), number(b[2]))
      else
        local mid = (a[2] + b[2]) / 2
        out[#out + 1] = ("C%s %s %s %s %s %s"):format(number(a[1]), number(mid), number(b[1]), number(mid),
          number(b[1]), number(b[2]))
      end
    end
  end
  return table.concat(out, " ")
end

---A node's text: its name and what marks it.
local function name_of(node)
  local text = node.display or model.show(node.id)
  if node.native then text = text .. " ◆" end
  if node.cut or node.cut_up then text = text .. " …" end
  return text
end

---The tooltip of a node: its name, package, path and, with sizes, what it adds and what removing it saves.
---@param node table
---@return string
function svg.tooltip(node)
  local parts = { node.display or model.show(node.id) }
  if node.package then parts[#parts + 1] = node.package .. (node.version and (" " .. node.version) or "") end
  if node.path and node.path ~= node.id and node.kind ~= "std" then parts[#parts + 1] = model.show(node.path) end
  if node.own then
    parts[#parts + 1] = t("own size") .. " " .. sizes.text(node.own)
    parts[#parts + 1] = t("if removed") .. " " .. sizes.text(node.saves or node.own)
  end
  return table.concat(parts, " · ")
end

---The graph as SVG text.
---@param graph table
---@param opts? {layout?: string, style?: string, href?: fun(id: string): string?, title?: string}
---@return string
function svg.render(graph, opts)
  opts = opts or {}
  local mode, style = opts.layout or "down", opts.style or "box"
  local placed = layout.compute(graph, { layout = mode, style = style, label = name_of })
  local in_cycle = {}
  for _, path in ipairs(graph.cycles) do
    for _, id in ipairs(path) do in_cycle[id] = true end
  end
  local width, height = math.ceil(placed.width), math.ceil(placed.height)
  local out = {
    ('<svg xmlns="http://www.w3.org/2000/svg" class="lg" viewBox="0 0 %d %d" width="%d" height="%d" role="img">')
      :format(width, height, width, height),
    "<title>" .. escape(opts.title or t("The module graph")) .. "</title>",
    "<style>" .. svg.style() .. "</style>",
    "<defs>",
    '<marker id="lg-arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">'
    .. '<path class="lg-arrow" ' .. svg.attr.arrow .. ' d="M0 0L10 5L0 10z"/></marker>',
    '<marker id="lg-arrow-cycle" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">'
    .. '<path class="lg-arrow-cycle" ' .. svg.attr.arrow_cycle .. ' d="M0 0L10 5L0 10z"/></marker>',
    "</defs>",
    '<g class="lg-edges">',
  }
  for _, edge in ipairs(placed.edges) do
    local from, to = graph.nodes[edge.from], graph.nodes[edge.to]
    out[#out + 1] = ('<path class="lg-edge%s" %s d="%s" marker-end="url(#%s)"><title>%s</title></path>'):format(
      edge.cycle and " lg-cycle" or "", edge.cycle and svg.attr.cycle or svg.attr.edge, path_of(edge, mode),
      edge.cycle and "lg-arrow-cycle" or "lg-arrow",
      escape(("%s → %s (%s)"):format(from.display or model.show(edge.from), to.display or model.show(edge.to),
        t("line {n}", { n = edge.line }))))
  end
  out[#out + 1] = "</g>"
  out[#out + 1] = '<g class="lg-nodes">'
  for _, id in ipairs(graph.order) do
    local node, box = graph.nodes[id], placed.nodes[id]
    local href = opts.href and opts.href(id)
    local parts = {}
    parts[#parts + 1] = ('<g class="lg-node lg-%s%s"><title>%s</title>'):format(node.kind,
      in_cycle[id] and " lg-in-cycle" or "", escape(svg.tooltip(node)))
    if style == "dot" then
      parts[#parts + 1] = ('<circle class="lg-dot-%s" %s cx="%s" cy="%s" r="5"/>'):format(node.kind,
        svg.fill(node.kind), number(box.x + 6), number(box.y + box.h / 2))
      parts[#parts + 1] = ('<text %s x="%s" y="%s">%s</text>'):format(svg.text_attr(node.kind), number(box.x + 16),
        number(box.y + box.h / 2 + 4.5), escape(name_of(node)))
    else
      parts[#parts + 1] = ('<rect class="lg-box" %s x="%s" y="%s" width="%s" height="%s" rx="4"/>'):format(
        in_cycle[id] and svg.attr.box_cycle or svg.attr.box, number(box.x), number(box.y), number(box.w),
        number(box.h))
      parts[#parts + 1] = ('<rect class="lg-stripe-%s" %s x="%s" y="%s" width="5" height="%s" rx="2"/>'):format(
        node.kind, svg.fill(node.kind), number(box.x), number(box.y), number(box.h))
      parts[#parts + 1] = ('<text %s x="%s" y="%s">%s</text>'):format(svg.text_attr(node.kind), number(box.x + 14),
        number(box.y + box.h / 2 + 4.5), escape(name_of(node)))
    end
    parts[#parts + 1] = "</g>"
    local body = table.concat(parts)
    if href then body = ('<a href="%s">%s</a>'):format(escape(href), body) end
    out[#out + 1] = body
  end
  out[#out + 1] = "</g>"
  out[#out + 1] = "</svg>"
  return table.concat(out, "\n") .. "\n"
end

return svg
