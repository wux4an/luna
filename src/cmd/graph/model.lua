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
local utf8 = require("@std.utf8")

local model = {}

model.VERSION = 1

---A name as it is shown (terminal, DOT, SVG, the doc page): invalid UTF-8 becomes U+FFFD, and control
---characters (C0, DEL, C1) and the bidirectional overrides become visible escapes (`\x1b`, `\u{202e}`).
---@param text string
---@return string
function model.show(text)
  text = utf8.sanitize(text)
  text = text:gsub("[%z\1-\31\127]", function(c) return ("\\x%02x"):format(c:byte()) end)
  text = text:gsub("\194([\128-\159])", function(c) return ("\\x%02x"):format(c:byte()) end)
  text = text:gsub("\226\128([\170-\174])", function(c) return ("\\u{%x}"):format(0x2000 + c:byte() - 128) end)
  text = text:gsub("\226\129([\166-\169])", function(c) return ("\\u{%x}"):format(0x2040 + c:byte() - 128) end)
  return text
end

---A name with its exact content for JSON, which must be valid UTF-8: each invalid byte is written `\xNN`.
---@param text string
---@return string
function model.exact(text)
  if utf8.valid(text) then return text end
  local out, at = {}, 1
  while at <= #text do
    local length, bad = utf8.len(text, at)
    if length then
      out[#out + 1] = text:sub(at)
      break
    end
    out[#out + 1] = text:sub(at, bad - 1)
    out[#out + 1] = ("\\x%02x"):format(text:byte(bad))
    at = bad + 1
  end
  return table.concat(out)
end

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
    if module and native[module] then
      graph.nodes[id].native = true
      graph.nodes[id].kind = "native"
    end
  end
end

---The package each module of a lock belongs to. A module in two packages belongs to the first by name,
---whatever the order of the table.
---@param lock? {packages: table<string, table>}
---@return table<string, table> by module name
function model.package_of(lock)
  local out = {}
  if not lock then return out end
  local names = {}
  for name in pairs(lock.packages) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    for _, module in ipairs(lock.packages[name].modules or {}) do
      if not out[module] then out[module] = lock.packages[name] end
    end
  end
  return out
end

---The modules of a lock, as a set: what the program may require from packages whose trees are not on disk.
---@param lock? {packages: table<string, table>}
---@return table<string, true>
function model.lock_modules(lock)
  local out = {}
  for module in pairs(model.package_of(lock)) do out[module] = true end
  return out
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
    warnings = {},
  }
  for i, warning in ipairs(program.warnings or {}) do graph.warnings[i] = model.show(warning) end
  local modules = {}
  for _, module in ipairs(program.modules) do modules[module.name] = module end
  local build_natives = {}
  for _, native in ipairs(program.build_natives or {}) do build_natives[native.name] = native end
  local package_of = model.package_of(opts.lock)
  local shown = {}
  graph.nodes[entry] = {
    id = entry,
    kind = "lua",
    path = program.entry.chunkname:sub(2),
    entry = true,
    display = model.show(entry),
  }
  shown[graph.nodes[entry].display] = true
  graph.order[1] = entry

  local function add_node(id)
    if graph.nodes[id] then return end
    local module = modules[id]
    local node = { id = id }
    if module then
      node.path = not is_std(id) and module.chunkname and module.chunkname:sub(2) or nil
      if is_std(id) then
        node.kind = "std"
      elseif module.absent or (module.chunkname and module.chunkname:sub(2, 12) == ".luna/deps/") then
        -- a module under the project's own .luna/deps (chunknames are relative to the root), or one the lock
        -- gives to a package whose tree is not on disk
        node.kind = "dependency"
        node.missing = module.absent or nil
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
    -- the name as it is shown: clean, and one per node
    local display = model.show(id)
    local taken, n = display, 1
    while shown[taken] do
      n = n + 1
      taken = ("%s (%d)"):format(display, n)
    end
    shown[taken] = true
    node.display = taken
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
  -- what removing a module saves is counted on the graph that is shown
  if graph.total then require("luna.cmd.graph.sizes").resave(out) end
  return out
end

-- Breadth first distances along `next_of` from `starts`: id -> number of requires on the shortest path.
local function distances(starts, next_of)
  local dist, queue, head = {}, {}, 1
  for _, id in ipairs(starts) do
    if dist[id] == nil then
      dist[id] = 0
      queue[#queue + 1] = id
    end
  end
  while head <= #queue do
    local id = queue[head]
    head = head + 1
    for _, to in ipairs(next_of[id]) do
      if dist[to] == nil then
        dist[to] = dist[id] + 1
        queue[#queue + 1] = to
      end
    end
  end
  return dist
end

---`--depth N`: the nodes at most N requires away from the start by their shortest path (never the path the
---tree happens to show them under): the entry's own requires stay at 1. After `--focus` the start is the
---focused module and the count goes both ways, down through what it depends on (`cut` marks a node that lost
---what it depends on) and up through what uses it (`cut_up` marks one that lost its users).
---@param graph table
---@param limit integer
---@return table graph
function model.depth(graph, limit)
  local uses, users = model.adjacency(graph)
  local down, up
  if graph.focus then
    down, up = distances({ graph.focus }, uses), distances({ graph.focus }, users)
  else
    local has_in, starts = {}, {}
    for _, edge in ipairs(graph.edges) do has_in[edge.to] = true end
    for _, id in ipairs(graph.order) do
      if not has_in[id] then starts[#starts + 1] = id end
    end
    down = distances(starts, uses)
    for _, id in ipairs(graph.order) do -- what only a cycle leads to
      if down[id] == nil then
        for other, d in pairs(distances({ id }, uses)) do down[other] = down[other] or d end
      end
    end
  end
  local keep = {}
  for _, id in ipairs(graph.order) do
    if (down[id] and down[id] <= limit) or (up and up[id] and up[id] <= limit) then keep[id] = true end
  end
  local out = restrict(graph, keep)
  for _, edge in ipairs(graph.edges) do
    if keep[edge.from] and not keep[edge.to] and down[edge.from] then out.nodes[edge.from].cut = true end
    if up and keep[edge.to] and not keep[edge.from] and up[edge.to] then out.nodes[edge.to].cut_up = true end
  end
  out.focus = graph.focus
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
