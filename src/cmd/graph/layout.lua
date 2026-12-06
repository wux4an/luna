-- `luna graph --format svg`'s layout (internals/specs/luna-graph.md): layered, Sugiyama style.
--   layers by longest path from the roots, the edges that close a cycle left out;
--   an order inside each layer by barycentre sweeps;
--   positions across the layer that follow the neighbours, never closer than the boxes allow; a layer wider
--   than a budget wraps into rows (`down`) or columns (`right`);
--   `down` (layers top to bottom), `right` (left to right) or `radial` (a ring per layer, the entry in the middle).
-- Pure and deterministic: the same graph gives the same numbers.
local layout = {}

-- The font's advance widths, in thousandths of an em. The labels are set in JetBrains Mono (the
-- site's code font), whose every glyph is 600 wide; the fallbacks (Menlo, Consolas, DejaVu Sans
-- Mono) are within a few percent. Characters outside ASCII (East Asian wide ones) take two cells.
layout.FONT_SIZE = 13
layout.ADVANCE = { default = 600, wide = 1200 }

---The width of `text` in pixels.
---@param text string
---@return number
function layout.text_width(text)
  local width = 0
  local i = 1
  while i <= #text do
    local byte = text:byte(i)
    local size = byte < 0x80 and 1 or byte < 0xE0 and 2 or byte < 0xF0 and 3 or 4
    local wide = size == 3 and byte >= 0xE3 or size == 4
    width = width + (wide and layout.ADVANCE.wide or layout.ADVANCE.default)
    i = i + size
  end
  return width * layout.FONT_SIZE / 1000
end

local GAP_ACROSS, GAP_ALONG, MARGIN = 20, 52, 24
-- A layer wider than BUDGET pixels across wraps into rows (down) or columns (right), GAP_ROW apart.
local BUDGET, GAP_ROW = 1400, 14

---The size of a node's footprint.
---@param label string
---@param style string "box" or "dot"
---@return number width
---@return number height
function layout.node_size(label, style)
  local text = layout.text_width(label)
  if style == "dot" then return text + 18, 20 end
  return text + 28, 28
end

local function sort_stable(list, key)
  local index = {}
  for i, item in ipairs(list) do index[item] = i end
  table.sort(list, function(a, b)
    local ka, kb = key(a), key(b)
    if ka ~= kb then return ka < kb end
    return index[a] < index[b]
  end)
end

---@param graph table nodes (order), edges (cycle marks)
---@param opts {layout: string, style: string, label?: fun(node: table): string}
---@return table result {nodes = {[id] = {x, y, w, h, layer}}, edges = {{from, to, points, cycle}}, width, height}
function layout.compute(graph, opts)
  local mode = opts.layout or "down"
  local style = opts.style or "box"
  local label = opts.label or function(node) return node.id end
  local ids = graph.order
  local index = {}
  for i, id in ipairs(ids) do index[id] = i end

  -- layers: longest path over the edges that do not close a cycle
  local dag, outs, ins, indegree = {}, {}, {}, {}
  for _, id in ipairs(ids) do outs[id], ins[id], indegree[id] = {}, {}, 0 end
  for _, edge in ipairs(graph.edges) do
    if not edge.cycle and index[edge.from] and index[edge.to] then
      dag[#dag + 1] = edge
      outs[edge.from][#outs[edge.from] + 1] = edge.to
      ins[edge.to][#ins[edge.to] + 1] = edge.from
      indegree[edge.to] = indegree[edge.to] + 1
    end
  end
  local layer, queue, head = {}, {}, 1
  for _, id in ipairs(ids) do
    layer[id] = 0
    if indegree[id] == 0 then queue[#queue + 1] = id end
  end
  while head <= #queue do
    local id = queue[head]
    head = head + 1
    for _, to in ipairs(outs[id]) do
      if layer[id] + 1 > layer[to] then layer[to] = layer[id] + 1 end
      indegree[to] = indegree[to] - 1
      if indegree[to] == 0 then queue[#queue + 1] = to end
    end
  end

  -- items of each layer: the nodes and a dummy for each layer an edge crosses
  local size, items = {}, {}
  local depth = 0
  for _, id in ipairs(ids) do
    local w, h = layout.node_size(label(graph.nodes[id]), style)
    size[id] = { w = w, h = h }
    depth = math.max(depth, layer[id])
  end
  for k = 0, depth do items[k] = {} end
  local key = {}
  for i, id in ipairs(ids) do
    items[layer[id]][#items[layer[id]] + 1] = id
    key[id] = i
  end
  local chains = {}
  local up, down = {}, {}
  for _, id in ipairs(ids) do up[id], down[id] = {}, {} end
  local function link(a, b)
    down[a][#down[a] + 1] = b
    up[b][#up[b] + 1] = a
  end
  for n, edge in ipairs(dag) do
    local chain = { edge.from }
    for k = layer[edge.from] + 1, layer[edge.to] - 1 do
      local dummy = ("~%d~%d"):format(n, k)
      size[dummy] = { w = 8, h = 8, dummy = true }
      key[dummy] = index[edge.from] + 0.5 + n / 100000
      up[dummy], down[dummy] = {}, {}
      items[k][#items[k] + 1] = dummy
      chain[#chain + 1] = dummy
    end
    chain[#chain + 1] = edge.to
    for i = 1, #chain - 1 do link(chain[i], chain[i + 1]) end
    chains[#chains + 1] = { edge = edge, chain = chain }
  end
  for k = 0, depth do sort_stable(items[k], function(id) return key[id] end) end

  -- barycentre sweeps
  local position = {}
  local function reindex(k)
    for i, id in ipairs(items[k]) do position[id] = i end
  end
  for k = 0, depth do reindex(k) end
  local function sweep(k, neighbours)
    local bary = {}
    for _, id in ipairs(items[k]) do
      local list = neighbours[id]
      if #list == 0 then
        bary[id] = position[id]
      else
        local sum = 0
        for _, other in ipairs(list) do sum = sum + position[other] end
        bary[id] = sum / #list
      end
    end
    sort_stable(items[k], function(id) return bary[id] end)
    reindex(k)
  end
  for _ = 1, 6 do
    for k = 1, depth do sweep(k, up) end
    for k = depth - 1, 0, -1 do sweep(k, down) end
  end

  local function across(id) return mode == "right" and size[id].h or size[id].w end
  local function along(id) return mode == "right" and size[id].w or size[id].h end

  local result = { nodes = {}, edges = {}, layers = depth + 1 }
  local centre = {} -- id -> {x, y}: the centre of each item (nodes and dummies)

  if mode == "radial" then
    local radius = {}
    local angle_of = {}
    local previous_diag, previous_radius = 0, 0
    for k = 0, depth do
      local list = items[k]
      local diag = {}
      local widest = 0
      for i, id in ipairs(list) do
        diag[i] = size[id].dummy and 12 or math.sqrt(size[id].w ^ 2 + size[id].h ^ 2)
        widest = math.max(widest, diag[i])
      end
      local n = #list
      local r
      if k == 0 and n == 1 then
        r = 0
      else
        r = k == 0 and 0 or previous_radius + (previous_diag + widest) / 2 + 36
        local function enough(rr)
          if n == 1 then return true end
          for i = 1, n do
            local j = i % n + 1
            local a1 = 2 * math.pi * (i - 1) / n
            local a2 = 2 * math.pi * (j - 1) / n
            local d = math.sqrt((rr * math.cos(a1) - rr * math.cos(a2)) ^ 2 + (rr * math.sin(a1) - rr * math.sin(a2)) ^ 2)
            if i ~= j and d < (diag[i] + diag[j]) / 2 + GAP_ACROSS / 2 then return false end
          end
          return true
        end
        if r == 0 then r = 24 end
        while not enough(r) do r = r + 6 end
      end
      radius[k] = r
      for i, id in ipairs(list) do
        local a = -math.pi / 2 + 2 * math.pi * (i - 1) / n
        angle_of[id] = a
        centre[id] = { r * math.cos(a), r * math.sin(a) }
      end
      previous_diag, previous_radius = widest, r
    end
  else
    -- a layer past the budget wraps: its items, in order, are cut into rows
    local rows = {}
    for k = 0, depth do
      rows[k] = {}
      local current, used = {}, 0
      for _, id in ipairs(items[k]) do
        if #current > 0 and used + across(id) > BUDGET then
          rows[k][#rows[k] + 1] = current
          current, used = {}, 0
        end
        current[#current + 1] = id
        used = used + across(id) + GAP_ACROSS
      end
      if #current > 0 then rows[k][#rows[k] + 1] = current end
    end
    -- positions across the layers
    local across_pos = {}
    for k = 0, depth do
      for _, row in ipairs(rows[k]) do
        local x = 0
        for _, id in ipairs(row) do
          across_pos[id] = x + across(id) / 2
          x = x + across(id) + GAP_ACROSS
        end
      end
    end
    local function separate(list, desired)
      local left, right = {}, {}
      local n = #list
      for i, id in ipairs(list) do
        local at = desired[id]
        if i > 1 then
          at = math.max(at, left[i - 1] + (across(list[i - 1]) + across(id)) / 2 + GAP_ACROSS)
        end
        left[i] = at
      end
      for i = n, 1, -1 do
        local id = list[i]
        local at = desired[id]
        if i < n then
          at = math.min(at, right[i + 1] - (across(list[i + 1]) + across(id)) / 2 - GAP_ACROSS)
        end
        right[i] = at
      end
      -- the two placements both keep every gap, so their mean does
      for i, id in ipairs(list) do desired[id] = (left[i] + right[i]) / 2 end
    end
    local function pull(k, neighbours)
      local desired = {}
      for _, id in ipairs(items[k]) do
        local list = neighbours[id]
        if #list == 0 then
          desired[id] = across_pos[id]
        else
          local sum = 0
          for _, other in ipairs(list) do sum = sum + across_pos[other] end
          desired[id] = sum / #list
        end
      end
      for _, row in ipairs(rows[k]) do separate(row, desired) end
      for _, id in ipairs(items[k]) do across_pos[id] = desired[id] end
    end
    for _ = 1, 8 do
      for k = 1, depth do pull(k, up) end
      for k = depth - 1, 0, -1 do pull(k, down) end
    end
    -- the layers (and the rows of a wrapped one) along the other axis
    local along_pos, at = {}, 0
    for k = 0, depth do
      for r, row in ipairs(rows[k]) do
        local thick = 0
        for _, id in ipairs(row) do
          if not size[id].dummy then thick = math.max(thick, along(id)) end
        end
        for _, id in ipairs(row) do along_pos[id] = at + thick / 2 end
        at = at + thick + (r < #rows[k] and GAP_ROW or GAP_ALONG)
      end
    end
    for k = 0, depth do
      for _, id in ipairs(items[k]) do
        if mode == "right" then
          centre[id] = { along_pos[id], across_pos[id] }
        else
          centre[id] = { across_pos[id], along_pos[id] }
        end
      end
    end
  end

  -- to the page: everything at least MARGIN from the top left
  local min_x, min_y, max_x, max_y = math.huge, math.huge, -math.huge, -math.huge
  for id, c in pairs(centre) do
    -- (a radial edge is a straight line: its dummies are nowhere, and must not widen the page)
    if not (mode == "radial" and size[id].dummy) then
      local half_w, half_h = size[id].w / 2, size[id].h / 2
      if size[id].dummy then half_w, half_h = 4, 4 end
      min_x, min_y = math.min(min_x, c[1] - half_w), math.min(min_y, c[2] - half_h)
      max_x, max_y = math.max(max_x, c[1] + half_w), math.max(max_y, c[2] + half_h)
    end
  end
  if min_x == math.huge then min_x, min_y, max_x, max_y = 0, 0, 0, 0 end
  local dx, dy = MARGIN - min_x, MARGIN - min_y
  for _, c in pairs(centre) do c[1], c[2] = c[1] + dx, c[2] + dy end
  result.width = max_x - min_x + 2 * MARGIN
  result.height = max_y - min_y + 2 * MARGIN

  for _, id in ipairs(ids) do
    local c = centre[id]
    result.nodes[id] = {
      x = c[1] - size[id].w / 2,
      y = c[2] - size[id].h / 2,
      w = size[id].w,
      h = size[id].h,
      layer = layer[id],
    }
  end

  -- where an edge leaves a node and where it arrives
  local function anchor(id, leaving)
    local n = result.nodes[id]
    local cx, cy = n.x + n.w / 2, n.y + n.h / 2
    if style == "dot" then return { n.x + 6, cy } end
    if mode == "radial" then return { cx, cy } end
    if mode == "right" then return { leaving and n.x + n.w or n.x, cy } end
    return { cx, leaving and n.y + n.h or n.y }
  end
  for _, entry in ipairs(chains) do
    local points = { anchor(entry.edge.from, true) }
    if mode ~= "radial" then
      for i = 2, #entry.chain - 1 do points[#points + 1] = centre[entry.chain[i]] end
    end
    points[#points + 1] = anchor(entry.edge.to, false)
    result.edges[#result.edges + 1] = {
      from = entry.edge.from,
      to = entry.edge.to,
      line = entry.edge.line,
      points = points,
    }
  end
  for _, edge in ipairs(graph.edges) do
    if edge.cycle and result.nodes[edge.from] and result.nodes[edge.to] then
      result.edges[#result.edges + 1] = {
        from = edge.from,
        to = edge.to,
        line = edge.line,
        cycle = true,
        points = { anchor(edge.from, true), anchor(edge.to, false) },
      }
    end
  end
  return result
end

return layout
