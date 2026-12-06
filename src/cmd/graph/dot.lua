-- `luna graph --format dot` and `--format json` (internals/specs/luna-graph.md): the same graph for other
-- tools. Both are the same bytes for the same graph (a fixed order of nodes, edges and keys).
local json = require("@std.json")

local dot = {}

local function quote(text)
  return '"' .. text:gsub('[\\"]', "\\%0"):gsub("\n", "\\n") .. '"'
end

local COLORS = { lua = "#404040", std = "#8a8a8a", native = "#8a8a8a", dependency = "#2a6fbb" }

---The graph as Graphviz DOT.
---@param graph table
---@return string
function dot.encode(graph)
  local out = { "digraph luna {", "  rankdir=TB;", '  node [shape=box, fontname="monospace"];' }
  for _, id in ipairs(graph.order) do
    local node = graph.nodes[id]
    local label = id
    if node.package then label = label .. "\\n[" .. node.package .. "]" end
    local attrs = { "label=" .. quote(label):gsub("\\\\n", "\\n"), "color=" .. quote(COLORS[node.kind] or "#404040") }
    if node.kind == "native" then attrs[#attrs + 1] = "style=dashed" end
    if node.own then attrs[#attrs + 1] = "tooltip=" .. quote(("%d bytes"):format(node.own)) end
    out[#out + 1] = ("  %s [%s];"):format(quote(id), table.concat(attrs, ", "))
  end
  for _, edge in ipairs(graph.edges) do
    local attrs = { "label=" .. quote(tostring(edge.line)) }
    if edge.cycle then
      attrs[#attrs + 1] = 'color="#c0392b"'
      attrs[#attrs + 1] = "style=dashed"
    end
    out[#out + 1] = ("  %s -> %s [%s];"):format(quote(edge.from), quote(edge.to), table.concat(attrs, ", "))
  end
  out[#out + 1] = "}"
  return table.concat(out, "\n") .. "\n"
end

local function enc(value)
  return json.encode(value)
end

---The graph as JSON: `version`, `entry`, `nodes` (kind, path, package, size), `edges` (with the line of the
---`require`), `cycles`, `warnings`.
---@param graph table
---@return string
function dot.json(graph)
  local nodes = {}
  for _, id in ipairs(graph.order) do
    local node = graph.nodes[id]
    local fields = { '"id":' .. enc(id), '"kind":' .. enc(node.kind) }
    if node.path then fields[#fields + 1] = '"path":' .. enc(node.path) end
    if node.package then
      fields[#fields + 1] = '"package":' .. enc(node.package)
      if node.version then fields[#fields + 1] = '"version":' .. enc(node.version) end
    end
    if node.native then fields[#fields + 1] = '"native":true' end
    if node.own then
      fields[#fields + 1] = '"size":' .. ("%d"):format(node.own)
      fields[#fields + 1] = '"saves":' .. ("%d"):format(node.saves or node.own)
    end
    nodes[#nodes + 1] = "    {" .. table.concat(fields, ",") .. "}"
  end
  local edges = {}
  for _, edge in ipairs(graph.edges) do
    edges[#edges + 1] = ('    {"from":%s,"to":%s,"line":%d%s}'):format(enc(edge.from), enc(edge.to), edge.line,
      edge.cycle and ',"cycle":true' or "")
  end
  local cycles = {}
  for _, path in ipairs(graph.cycles) do
    local items = {}
    for i, id in ipairs(path) do items[i] = enc(id) end
    cycles[#cycles + 1] = "    [" .. table.concat(items, ",") .. "]"
  end
  local warnings = {}
  for i, text in ipairs(graph.warnings or {}) do warnings[i] = "    " .. enc(text) end
  local function list(items)
    return #items == 0 and "[]" or "[\n" .. table.concat(items, ",\n") .. "\n  ]"
  end
  local out = { "{", ('  "version": %d,'):format(graph.version), ('  "entry": %s,'):format(enc(graph.entry)) }
  if graph.total then
    out[#out + 1] = ('  "total": %d,'):format(graph.total)
    if graph.runtime then out[#out + 1] = ('  "runtime": %d,'):format(graph.runtime) end
  end
  out[#out + 1] = '  "nodes": ' .. list(nodes) .. ","
  out[#out + 1] = '  "edges": ' .. list(edges) .. ","
  out[#out + 1] = '  "cycles": ' .. list(cycles) .. ","
  out[#out + 1] = '  "warnings": ' .. list(warnings)
  out[#out + 1] = "}"
  return table.concat(out, "\n") .. "\n"
end

return dot
