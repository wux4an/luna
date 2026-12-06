-- `luna graph`'s terminal views (internals/specs/luna-graph.md): the tree (the default), with branches,
-- and the grouped view. Text lines, painted for a colour depth and cut to the terminal's width.
local color = require("@std.color")
local tty = require("@std.tty")
local model = require("luna.cmd.graph.model")
local sizes = require("luna.cmd.graph.sizes")
local t = require("luna.cmd.lib.i18n")

local tree = {}

local DIM = { dim = true }
local STYLES = {
  lua = {},
  std = DIM,
  native = DIM,
  dependency = { fg = "cyan" },
}

local function paint(text, spec, depth)
  if (depth or 0) == 0 or not spec or next(spec) == nil then return text end
  return color.paint(text, spec, depth)
end

-- The text cut to `columns` display columns (with an ellipsis), never inside a UTF-8 character.
local function fit(text, columns)
  if tty.width(text) <= columns then return text end
  local cut = math.max(columns - 1, 1)
  while tty.width(text:sub(1, cut)) > columns - 1 and cut > 1 do cut = cut - 1 end
  while cut > 1 and text:byte(cut + 1) and text:byte(cut + 1) >= 128 and text:byte(cut + 1) < 192 do cut = cut - 1 end
  return text:sub(1, cut) .. "…"
end

-- The name of a node as the tree shows it, without paint: `name [package] ◆`.
local function label(node)
  local text = node.id
  if node.kind == "dependency" and node.package then text = text .. " [" .. node.package .. "]" end
  if node.native then text = text .. " ◆" end
  return text
end
tree.label = label

local function columns_of(opts)
  return opts.width or 80
end

-- Lines for a forest: `roots`, each with the ids `next_of` gives, the first time a node is met expanded and
-- later ones as `name ↑`; an edge that closes a cycle is `name ↺`.
local function forest(graph, roots, next_of, closing, opts)
  local lines = {}
  local printed = {}
  local width = columns_of(opts)
  local reserve = opts.sizes and 26 or 0
  local function emit(prefix, id, mark)
    local node = graph.nodes[id]
    local text = label(node) .. (mark and (" " .. mark) or "") .. (node.cut and " …" or "")
    local room = math.max(width - tty.width(prefix) - reserve, 12)
    local shown = fit(text, room)
    local painted = paint(shown, mark and DIM or STYLES[node.kind], opts.depth)
    local line = prefix .. (opts.wrap and opts.wrap(id, painted) or painted)
    if opts.sizes then
      local pad = math.max(width - reserve - tty.width(prefix) - tty.width(shown), 1)
      local own = (not mark) and sizes.text(node.own or 0) or ""
      local saves = (not mark) and node.saves and node.saves > (node.own or 0) and sizes.text(node.saves) or ""
      line = line .. (" "):rep(pad) .. ("%11s %11s"):format(own, saves)
    end
    lines[#lines + 1] = line
  end
  local function walk(id, prefix, branch_prefix, stack)
    local children = next_of[id] or {}
    stack[id] = true
    for i, child in ipairs(children) do
      local last = i == #children
      local connector = last and "└── " or "├── "
      local below = branch_prefix .. (last and "    " or "│   ")
      if stack[child] and closing[id .. "\0" .. child] then
        emit(branch_prefix .. connector, child, "↺")
      elseif printed[child] then
        emit(branch_prefix .. connector, child, "↑")
      else
        printed[child] = true
        emit(branch_prefix .. connector, child)
        walk(child, prefix, below, stack)
      end
    end
    stack[id] = nil
  end
  for _, root in ipairs(roots) do
    if not printed[root] then
      printed[root] = true
      emit("", root)
      walk(root, "", "", {})
    end
  end
  return lines
end

local function roots_of(graph)
  local has_in = {}
  for _, edge in ipairs(graph.edges) do has_in[edge.to] = true end
  local roots = {}
  for _, id in ipairs(graph.order) do
    if not has_in[id] then roots[#roots + 1] = id end
  end
  if #roots == 0 then roots[1] = graph.entry end
  return roots
end

local function closing_set(graph)
  local out = {}
  for _, edge in ipairs(graph.edges) do
    if edge.cycle then out[edge.from .. "\0" .. edge.to] = true end
  end
  return out
end

local function footer(graph, opts, lines)
  if #graph.cycles > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = paint(t("cycles") .. ":", { bold = true }, opts.depth)
    for _, path in ipairs(graph.cycles) do lines[#lines + 1] = "  " .. table.concat(path, " → ") end
  end
  if #(graph.warnings or {}) > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = paint(t("non-literal requires") .. ":", { bold = true }, opts.depth)
    for _, warning in ipairs(graph.warnings) do lines[#lines + 1] = "  " .. warning end
  end
end

local function header(opts, lines)
  if not opts.sizes then return end
  local width = columns_of(opts)
  lines[#lines + 1] = (" "):rep(math.max(width - 26, 1)) .. ("%11s %11s"):format(t("own size"), t("if removed"))
end

local function total_lines(graph, opts, lines)
  if not opts.sizes then return end
  lines[#lines + 1] = ""
  if graph.runtime then
    lines[#lines + 1] = t("runtime (the Lua VM): {size}", { size = sizes.text(graph.runtime) })
  end
  lines[#lines + 1] = t("modules: {size}", { size = sizes.text(graph.total or 0) })
end

---The tree of the graph, as text lines.
---@param graph table
---@param opts? {depth?: integer, width?: integer, sizes?: boolean}  depth: the colour depth (0 none)
---@return string[]
function tree.lines(graph, opts)
  opts = opts or {}
  local uses, users = model.adjacency(graph)
  local closing = closing_set(graph)
  local lines = {}
  header(opts, lines)
  if graph.focus then
    local focus = graph.focus
    lines[#lines + 1] = paint(t("used by"), { bold = true }, opts.depth)
    local before = forest(graph, { focus }, users, {}, { depth = opts.depth, width = opts.width, wrap = opts.wrap })
    -- the focus itself is the first line of each forest: the users hang under it
    if #before > 1 then
      for i = 2, #before do lines[#lines + 1] = before[i] end
    else
      lines[#lines + 1] = "  " .. t("nothing")
    end
    lines[#lines + 1] = ""
    local after = forest(graph, { focus }, uses, closing, opts)
    lines[#lines + 1] = after[1]
    lines[#lines + 1] = paint(t("depends on"), { bold = true }, opts.depth)
    if #after > 1 then
      for i = 2, #after do lines[#lines + 1] = after[i] end
    else
      lines[#lines + 1] = "  " .. t("nothing")
    end
  else
    for _, line in ipairs(forest(graph, roots_of(graph), uses, closing, opts)) do lines[#lines + 1] = line end
  end
  total_lines(graph, opts, lines)
  footer(graph, opts, lines)
  return lines
end

---The grouped view: the project's modules (what each depends on), then the packages and @std's modules
---with who uses them.
---@param graph table
---@param opts? {depth?: integer, width?: integer, sizes?: boolean}
---@return string[]
function tree.grouped(graph, opts)
  opts = opts or {}
  local uses, users = model.adjacency(graph)
  local blocks = { project = {}, dependency = {}, std = {} }
  for _, id in ipairs(graph.order) do
    local node = graph.nodes[id]
    local key = (node.kind == "dependency") and "dependency" or
      ((node.kind == "std" or id:sub(1, 5) == "@std.") and "std" or "project")
    local list = blocks[key]
    list[#list + 1] = id
  end
  local lines = {}
  local width = columns_of(opts)
  local function names(list)
    local out = {}
    for i, id in ipairs(list) do out[i] = id end
    table.sort(out)
    return table.concat(out, ", ")
  end
  local function size_of(id)
    local node = graph.nodes[id]
    return opts.sizes and ("  " .. sizes.text(node.own or 0)) or ""
  end
  local function block(title, list, relation, next_of)
    if #list == 0 then return end
    if #lines > 0 then lines[#lines + 1] = "" end
    lines[#lines + 1] = paint(("%s (%d)"):format(title, #list), { bold = true }, opts.depth)
    for _, id in ipairs(list) do
      local node = graph.nodes[id]
      local head = "  " .. paint(label(node), STYLES[node.kind], opts.depth) .. size_of(id)
      lines[#lines + 1] = head
      local related = next_of[id]
      if #related > 0 then
        local text = "      " .. relation .. ": " .. names(related)
        lines[#lines + 1] = paint(fit(text, width), DIM, opts.depth)
      end
    end
  end
  block(t("project"), blocks.project, t("depends on"), uses)
  block(t("packages"), blocks.dependency, t("used by"), users)
  block("@std", blocks.std, t("used by"), users)
  total_lines(graph, opts, lines)
  footer(graph, opts, lines)
  return lines
end

return tree
