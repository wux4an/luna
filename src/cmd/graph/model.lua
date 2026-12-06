-- `luna graph`'s model (internals/specs/luna-graph.md): the graph of a program from the edges
-- luna.cmd.build.resolve records (literal requires found on bytecode), its cycles, `--std`'s
-- collapse, `--focus` and `--depth`. Pure: no files, no terminal.
--
-- graph = {
--   version = 1,
--   entry = <id>,
--   nodes = { [id] = node }, order = { id, ... },     -- order: the entry, then first met, in require order
--   edges = { {from, to, line, cycle?}, ... },        -- require order; `cycle`: the edge that closes a cycle
--   cycles = { { id, ..., id }, ... },                -- each as a path that ends where it starts
--   warnings = { text, ... },
-- }
-- node = { id, kind = "lua"|"std"|"native"|"dependency", path?, package?, version?, generated?, native?,
--          own?, saves?, cut? }   (own and saves are bytes, set by luna.cmd.graph.sizes)
local model = {}

model.VERSION = 1

local function is_std(id)
  return id:sub(1, 5) == "@std."
end

---The @std module a name belongs to (`@std.http.server` is `http`), or nil.
---@param id string
---@return string?
function model.std_module(id)
  return id:match("^@std%.([%w_]+)")
end

local function entry_id(program)
  return (program.entry.chunkname:gsub("^@", ""))
end

-- Marks the edges that close a cycle (a depth first walk from the roots, edges in require order) and
-- lists each cycle as the path from where it closes to where it starts again.
function model.mark_cycles(graph)
  local out = {}
  for _, edge in ipairs(graph.edges) do
    edge.cycle = nil
    out[edge.from] = out[edge.from] or {}
    local list = out[edge.from]
    list[#list + 1] = edge
  end
  local has_in = {}
  for _, edge in ipairs(graph.edges) do has_in[edge.to] = true end
  local roots = {}
  for _, id in ipairs(graph.order) do
    if not has_in[id] then roots[#roots + 1] = id end
  end
  for _, id in ipairs(graph.order) do roots[#roots + 1] = id end
  local state, stack, cycles = {}, {}, {}
  local function walk(id)
    state[id] = 1
    stack[#stack + 1] = id
    for _, edge in ipairs(out[id] or {}) do
      if state[edge.to] == 1 then
        edge.cycle = true
        local path = {}
        local from
        for i, name in ipairs(stack) do
          if name == edge.to then from = i end
        end
        for i = from, #stack do path[#path + 1] = stack[i] end
        path[#path + 1] = edge.to
        cycles[#cycles + 1] = path
      elseif not state[edge.to] then
        walk(edge.to)
      end
    end
    stack[#stack] = nil
    state[id] = 2
  end
  for _, id in ipairs(roots) do
    if not state[id] then walk(id) end
  end
  graph.cycles = cycles
  return graph
end

-- Sets `native` on a std node whose module has a native core (a node of its own, or itself).
local function mark_natives(graph)
  local native = {}
  for _, id in ipairs(graph.order) do
    local module = model.std_module(id)
    local node = graph.nodes[id]
    if module and (node.kind == "native" or id:find(".native", 1, true)) then native[module] = true end
  end
  for _, id in ipairs(graph.order) do
    local module = model.std_module(id)
    if module and native[module] then graph.nodes[id].native = true end
  end
end

---The graph of a program.
---@param program table from `luna.cmd.build.resolve.program`
---@param opts? {lock?: table}  a decoded Luna.lock: the package of each dependency's module
---@return table graph
function model.build(program, opts)
  opts = opts or {}
  local entry = entry_id(program)
  local graph = {
    version = model.VERSION,
    entry = entry,
    nodes = {},
    order = {},
    edges = {},
    cycles = {},
    warnings = program.warnings or {},
  }
  local modules = {}
  for _, module in ipairs(program.modules) do modules[module.name] = module end
  local build_natives = {}
  for _, native in ipairs(program.build_natives or {}) do build_natives[native.name] = native end
  local package_of = {}
  if opts.lock then
    for _, package in pairs(opts.lock.packages) do
      for _, name in ipairs(package.modules) do package_of[name] = package end
    end
  end
  graph.nodes[entry] = { id = entry, kind = "lua", path = program.entry.chunkname:sub(2), entry = true }
  graph.order[1] = entry

  local function add_node(id)
    if graph.nodes[id] then return end
    local module = modules[id]
    local node = { id = id }
    if module then
      node.path = not is_std(id) and module.chunkname and module.chunkname:sub(2) or nil
      if is_std(id) then
        node.kind = "std"
      elseif module.path and module.path:find(".luna/deps/", 1, true) then
        node.kind = "dependency"
        local package = package_of[id]
        if package then node.package, node.version = package.name, package.version end
      else
        node.kind = "lua"
        node.generated = module.chunkname:sub(1, 7) == "@build/" or nil
      end
    elseif is_std(id) then
      node.kind = "native"
    elseif build_natives[id] then
      node.kind = "native"
      node.built = true
    else
      node.kind = "lua"
    end
    graph.nodes[id] = node
    graph.order[#graph.order + 1] = id
  end

  local seen = {}
  for _, edge in ipairs(program.edges or {}) do
    local from = edge.from == program.entry.chunkname and entry or edge.from
    add_node(edge.to)
    local key = from .. "\0" .. edge.to
    if not seen[key] and graph.nodes[from] then
      seen[key] = true
      graph.edges[#graph.edges + 1] = { from = from, to = edge.to, line = edge.line }
    end
  end
  mark_natives(graph)
  return model.mark_cycles(graph)
end

local function copy_node(node)
  local out = {}
  for key, value in pairs(node) do out[key] = value end
  return out
end

-- A graph with the nodes `keep` (a set) and the edges between them, in the order of `graph`.
local function restrict(graph, keep)
  local out = {
    version = graph.version,
    entry = graph.entry,
    nodes = {},
    order = {},
    edges = {},
    cycles = {},
    warnings = graph.warnings,
    total = graph.total,
    runtime = graph.runtime,
  }
  for _, id in ipairs(graph.order) do
    if keep[id] then
      out.nodes[id] = copy_node(graph.nodes[id])
      out.order[#out.order + 1] = id
    end
  end
  for _, edge in ipairs(graph.edges) do
    if keep[edge.from] and keep[edge.to] then
      out.edges[#out.edges + 1] = { from = edge.from, to = edge.to, line = edge.line }
    end
  end
  return model.mark_cycles(out)
end

---The edges that start at each node, and those that end there, as lists of ids in require order.
---@param graph table
---@return table<string, string[]> uses  what a node depends on
---@return table<string, string[]> users  what depends on a node
function model.adjacency(graph)
  local uses, users = {}, {}
  for _, id in ipairs(graph.order) do uses[id], users[id] = {}, {} end
  for _, edge in ipairs(graph.edges) do
    if uses[edge.from] and users[edge.to] then
      uses[edge.from][#uses[edge.from] + 1] = edge.to
      users[edge.to][#users[edge.to] + 1] = edge.from
    end
  end
  return uses, users
end

---Without `--std`: only the @std modules a module of the program requires itself are kept, each with the
---size of its parts (`own`), the native ones marked; the edges among @std modules go.
---@param graph table
---@return table graph
function model.collapse(graph)
  local keep = {}
  for _, id in ipairs(graph.order) do
    if not is_std(id) then keep[id] = true end
  end
  for _, edge in ipairs(graph.edges) do
    if is_std(edge.to) and not is_std(edge.from) then keep[edge.to] = true end
  end
  local out = restrict(graph, keep)
  -- what a hidden part adds goes to the module it belongs to: the visible node with the longest
  -- name that is a prefix of the hidden one's
  for _, id in ipairs(graph.order) do
    local node = graph.nodes[id]
    if is_std(id) and not keep[id] and node.own then
      local best
      for _, other in ipairs(out.order) do
        if is_std(other) and (id == other or id:sub(1, #other + 1) == other .. ".") and (not best or #other > #best) then
          best = other
        end
      end
      if best then out.nodes[best].own = (out.nodes[best].own or 0) + node.own end
    end
  end
  return out
end

-- The tree of first requires: the depth of each node when each is placed under the first module
-- that required it (what the terminal tree shows). -> depth by id
local function tree_depths(graph)
  local uses = model.adjacency(graph)
  local depth = {}
  local has_in = {}
  for _, edge in ipairs(graph.edges) do has_in[edge.to] = true end
  local function walk(id, level)
    depth[id] = level
    for _, to in ipairs(uses[id]) do
      if depth[to] == nil then walk(to, level + 1) end
    end
  end
  for _, id in ipairs(graph.order) do
    if not has_in[id] and depth[id] == nil then walk(id, 0) end
  end
  for _, id in ipairs(graph.order) do
    if depth[id] == nil then walk(id, 0) end
  end
  return depth
end

---`--depth N`: the nodes at most N levels down the tree of first requires. A node that lost what it
---requires is marked `cut`.
---@param graph table
---@param limit integer
---@return table graph
function model.depth(graph, limit)
  local depth = tree_depths(graph)
  local keep = {}
  for _, id in ipairs(graph.order) do
    if depth[id] <= limit then keep[id] = true end
  end
  local out = restrict(graph, keep)
  for _, edge in ipairs(graph.edges) do
    if keep[edge.from] and not keep[edge.to] then out.nodes[edge.from].cut = true end
  end
  return out
end

---Finds a node by what a person writes: its id, `std.x` for `@std.x`, a file path of the project.
---@param graph table
---@param name string
---@return string? id
function model.find(graph, name)
  if graph.nodes[name] then return name end
  local std = name:match("^std%.(.+)$")
  if std and graph.nodes["@std." .. std] then return "@std." .. std end
  for _, id in ipairs(graph.order) do
    local path = graph.nodes[id].path
    if path and (path == name or path:gsub("^%./", "") == name) then return id end
  end
  if graph.nodes[name .. ".lua"] then return name .. ".lua" end
  for _, id in ipairs(graph.order) do
    if id:gsub("%.lua$", "") == name then return id end
  end
  return nil
end

---`--focus`: what `id` depends on and what depends on it, with their edges.
---@param graph table
---@param id string
---@return table graph
function model.focus(graph, id)
  local uses, users = model.adjacency(graph)
  local keep = { [id] = true }
  local function reach(start, next_of)
    local stack = { start }
    while #stack > 0 do
      local current = table.remove(stack)
      for _, other in ipairs(next_of[current]) do
        if not keep[other] then
          keep[other] = true
          stack[#stack + 1] = other
        end
      end
    end
  end
  reach(id, uses)
  reach(id, users)
  local out = restrict(graph, keep)
  out.focus = id
  return out
end

---The nodes that depend on `id` (all the way up) and those it depends on (all the way down), apart.
---@param graph table
---@param id string
---@return string[] users
---@return string[] uses
function model.relations(graph, id)
  local uses, users = model.adjacency(graph)
  local function closure(next_of)
    local seen, out = { [id] = true }, {}
    local function walk(current)
      for _, other in ipairs(next_of[current]) do
        if not seen[other] then
          seen[other] = true
          out[#out + 1] = other
          walk(other)
        end
      end
    end
    walk(id)
    return out
  end
  return closure(users), closure(uses)
end

---The packages of a Luna.lock as a tree: the project's own dependencies at the top, each package with
---the packages it requires under it and the modules it provides.
---@param lock {packages: table<string, table>}
---@param direct string[]? the names the project requires (default: those no other package requires)
---@return table rows list of {name, version, modules, requires = {names}}, roots
function model.packages(lock, direct)
  local names = {}
  for name in pairs(lock.packages) do names[#names + 1] = name end
  table.sort(names)
  local required = {}
  local packages = {}
  for _, name in ipairs(names) do
    local package = lock.packages[name]
    local requires = {}
    for _, dependency in ipairs(package.requires or {}) do
      requires[#requires + 1] = dependency.name
      required[dependency.name] = true
    end
    table.sort(requires)
    local modules = { unpack(package.modules or {}) }
    table.sort(modules)
    packages[name] = {
      name = name,
      version = package.version,
      commit = package.commit,
      modules = modules,
      requires = requires,
    }
  end
  local roots = {}
  if direct then
    for _, name in ipairs(direct) do
      if packages[name] then roots[#roots + 1] = name end
    end
    table.sort(roots)
  else
    for _, name in ipairs(names) do
      if not required[name] then roots[#roots + 1] = name end
    end
  end
  return { packages = packages, roots = roots }
end

return model
