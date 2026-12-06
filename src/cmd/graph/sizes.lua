-- `luna graph --sizes` (internals/specs/luna-graph.md): what each node adds to a binary. A Lua module's
-- size is its bytecode as `luna build` embeds it; a native @std module's, its object for the target and
-- mode, taken from the build cache (compiled there when missing, as `luna build` would). What removing a
-- node would save is `savings`: only what nothing else still requires.
local fs = require("@std.fs")
local model = require("luna.cmd.graph.model")

local sizes = {}

---What removing each node saves: its own size and that of every node only it makes reachable from the
---entry (the nodes no other path leads to). Pure.
---@param graph table nodes carry `own`
---@return table<string, integer> saves by id
function sizes.savings(graph)
  local uses = model.adjacency(graph)
  local roots = {}
  local has_in = {}
  for _, edge in ipairs(graph.edges) do has_in[edge.to] = true end
  for _, id in ipairs(graph.order) do
    if not has_in[id] then roots[#roots + 1] = id end
  end
  if #roots == 0 then roots[1] = graph.entry end
  local total = 0
  for _, id in ipairs(graph.order) do total = total + (graph.nodes[id].own or 0) end
  local saves = {}
  for _, removed in ipairs(graph.order) do
    local seen = {}
    local sum = 0
    local function walk(id)
      if id == removed or seen[id] then return end
      seen[id] = true
      sum = sum + (graph.nodes[id].own or 0)
      for _, to in ipairs(uses[id]) do walk(to) end
    end
    for _, root in ipairs(roots) do walk(root) end
    saves[removed] = total - sum
  end
  return saves, total
end

---Sets `own` and `saves` on every node of `graph` from a table of own sizes, and `total` on the graph.
---@param graph table
---@param own table<string, integer>
---@param runtime? integer the size of the runtime object (the Lua VM), shown apart
function sizes.apply(graph, own, runtime)
  for _, id in ipairs(graph.order) do graph.nodes[id].own = own[id] or 0 end
  local saves, total = sizes.savings(graph)
  for _, id in ipairs(graph.order) do graph.nodes[id].saves = saves[id] end
  graph.total = total
  graph.runtime = runtime
end

---Recomputes `saves` and `total` from the `own` sizes of the graph as it is now (after `--std`'s collapse
---folded the hidden parts into their modules).
---@param graph table
function sizes.resave(graph)
  local saves, total = sizes.savings(graph)
  for _, id in ipairs(graph.order) do graph.nodes[id].saves = saves[id] end
  graph.total = total
end

---The own sizes of a resolved program: bytecode of its Lua modules, and the object of each native
---module (on one node of that module: its parts share one object).
---@param program table from `luna.cmd.build.resolve.program`
---@param graph table from `model.build`
---@param object fun(kind: string, name: string): string?, string?  path of an object (`"std"`, module) or (`"runtime"`)
---@return table<string, integer>? own
---@return integer|string runtime  the runtime object's size, or the message of the error
---@return string? code
function sizes.measure(program, graph, object)
  local own = {}
  own[graph.entry] = #program.entry.bytecode
  for _, module in ipairs(program.modules) do own[module.name] = #(module.bytecode or "") end
  -- A native module's parts share one object: it is counted once, on the same node whatever the order
  -- of the graph: the module's core, else the module itself, else the first of its parts.
  local holder, rank = {}, {}
  for _, id in ipairs(graph.order) do
    local node = graph.nodes[id]
    local module = model.std_module(id)
    if node.kind == "native" and not node.built and module then
      local base = "@std." .. module
      local r = id == base .. ".native" and 1 or id == base and 2 or 3
      if not rank[module] or r < rank[module] then holder[module], rank[module] = id, r end
    end
  end
  local modules = {}
  for module in pairs(holder) do modules[#modules + 1] = module end
  table.sort(modules)
  for _, module in ipairs(modules) do
    local path, err, code = object("std", module)
    if not path then return nil, err, code end
    local info = fs.stat(path)
    own[holder[module]] = (own[holder[module]] or 0) + (info and info.size or 0)
  end
  for _, native in ipairs(program.build_natives or {}) do
    local bytes = 0
    for _, file in ipairs(native.objects or {}) do
      local info = fs.stat(file)
      bytes = bytes + (info and info.size or 0)
    end
    own[native.name] = bytes
  end
  local path, err, code = object("runtime")
  if not path then return nil, err, code end
  local info = fs.stat(path)
  return own, info and info.size or 0
end

---A size as the reports print it: `812 B`, `14 KB`, `1.2 MB`.
---@param bytes integer
---@return string
function sizes.text(bytes)
  if bytes < 1024 then return ("%d B"):format(bytes) end
  if bytes < 1024 * 1024 then return ("%.1f KB"):format(bytes / 1024) end
  return ("%.2f MB"):format(bytes / (1024 * 1024))
end

return sizes
