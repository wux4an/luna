-- `luna graph --format svg` (internals/specs/luna-graph.md): the graph drawn by luna, no Graphviz and no
-- host program. Self-contained and without scripts: every node is a `<g>` with a `<title>` (hovering shows
-- the path and the size), the colours are luna doc's site's greys and one accent, dark and light from
-- `prefers-color-scheme`, the font its code font.
local layout = require("luna.cmd.graph.layout")
local sizes = require("luna.cmd.graph.sizes")
local t = require("luna.cmd.lib.i18n")

local svg = {}

---@param text string
---@return string
function svg.escape(text)
  return (text:gsub("[&<>\"]", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end

local escape = svg.escape

---The style block both images share (classes start with `lg-`, so the SVG can sit inside a page).
---@return string
function svg.style()
  return [[
.lg { --lg-fg: #0d0d0d; --lg-muted: #6b6b6b; --lg-line: #8c8c8c; --lg-box: #f3f3f3; --lg-edge: #c4c4c4; --lg-accent: #1a5fb4;
  --lg-lua: #0d0d0d; --lg-dependency: #5a5a5a; --lg-std: #a3a3a3; --lg-native: #a3a3a3; }
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) .lg { --lg-fg: #f3f3f3; --lg-muted: #a3a3a3; --lg-line: #6b6b6b; --lg-box: #1c1c1c; --lg-edge: #404040; --lg-accent: #6ea8fe;
    --lg-lua: #f3f3f3; --lg-dependency: #a3a3a3; --lg-std: #5a5a5a; --lg-native: #5a5a5a; }
}
:root[data-theme="dark"] .lg { --lg-fg: #f3f3f3; --lg-muted: #a3a3a3; --lg-line: #6b6b6b; --lg-box: #1c1c1c; --lg-edge: #404040; --lg-accent: #6ea8fe;
  --lg-lua: #f3f3f3; --lg-dependency: #a3a3a3; --lg-std: #5a5a5a; --lg-native: #5a5a5a; }
.lg text { font-family: "JetBrains Mono", ui-monospace, Menlo, Consolas, monospace; font-size: 13px; fill: var(--lg-fg); }
.lg .lg-edge { fill: none; stroke: var(--lg-line); stroke-width: 1.2; }
.lg .lg-cycle { stroke: var(--lg-accent); stroke-dasharray: 5 3; }
.lg .lg-arrow { fill: var(--lg-line); }
.lg .lg-arrow-cycle { fill: var(--lg-accent); }
.lg .lg-box { fill: var(--lg-box); stroke: var(--lg-edge); stroke-width: 1; }
.lg .lg-stripe-lua, .lg .lg-dot-lua { fill: var(--lg-lua); }
.lg .lg-stripe-dependency, .lg .lg-dot-dependency { fill: var(--lg-dependency); }
.lg .lg-stripe-std, .lg .lg-dot-std { fill: var(--lg-std); }
.lg .lg-stripe-native, .lg .lg-dot-native { fill: var(--lg-native); }
.lg .lg-std text, .lg .lg-native text { fill: var(--lg-muted); }
.lg .lg-in-cycle .lg-box { stroke: var(--lg-accent); }
.lg a:hover text { text-decoration: underline; }
.lg .lg-size { fill: var(--lg-muted); font-size: 11px; }]]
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
  local text = node.id
  if node.native then text = text .. " ◆" end
  return text
end

---The tooltip of a node: path (or package), kind and size.
---@param node table
---@return string
function svg.tooltip(node)
  local parts = { node.id }
  if node.package then parts[#parts + 1] = node.package .. (node.version and (" " .. node.version) or "") end
  if node.path and node.path ~= node.id and node.kind ~= "std" then parts[#parts + 1] = node.path end
  if node.own then
    parts[#parts + 1] = t("own size") .. " " .. sizes.text(node.own)
    if node.saves and node.saves > node.own then parts[#parts + 1] = t("if removed") .. " " .. sizes.text(node.saves) end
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
    .. '<path class="lg-arrow" d="M0 0L10 5L0 10z"/></marker>',
    '<marker id="lg-arrow-cycle" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">'
    .. '<path class="lg-arrow-cycle" d="M0 0L10 5L0 10z"/></marker>',
    "</defs>",
    '<g class="lg-edges">',
  }
  for _, edge in ipairs(placed.edges) do
    out[#out + 1] = ('<path class="lg-edge%s" d="%s" marker-end="url(#%s)"><title>%s</title></path>'):format(
      edge.cycle and " lg-cycle" or "", path_of(edge, mode), edge.cycle and "lg-arrow-cycle" or "lg-arrow",
      escape(("%s → %s (%s)"):format(edge.from, edge.to, t("line {n}", { n = edge.line }))))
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
      parts[#parts + 1] = ('<circle class="lg-dot-%s" cx="%s" cy="%s" r="5"/>'):format(node.kind, number(box.x + 6),
        number(box.y + box.h / 2))
      parts[#parts + 1] = ('<text x="%s" y="%s">%s</text>'):format(number(box.x + 16), number(box.y + box.h / 2 + 4.5),
        escape(name_of(node)))
    else
      parts[#parts + 1] = ('<rect class="lg-box" x="%s" y="%s" width="%s" height="%s" rx="4"/>'):format(number(box.x),
        number(box.y), number(box.w), number(box.h))
      parts[#parts + 1] = ('<rect class="lg-stripe-%s" x="%s" y="%s" width="5" height="%s" rx="2"/>'):format(node.kind,
        number(box.x), number(box.y), number(box.h))
      parts[#parts + 1] = ('<text x="%s" y="%s">%s</text>'):format(number(box.x + 14), number(box.y + box.h / 2 + 4.5),
        escape(name_of(node)))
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
