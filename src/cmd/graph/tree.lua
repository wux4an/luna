-- `luna graph`'s terminal views (internals/specs/luna-graph.md): the tree (the default), with branches,
-- and the grouped view. Text lines, painted for a colour depth and cut to the terminal's width.
local color = require("@std.color")
local tty = require("@std.tty")
local utf8 = require("@std.utf8")
local model = require("luna.cmd.graph.model")
local sizes = require("luna.cmd.graph.sizes")
local t = require("luna.cmd.lib.i18n")

local tree = {}

-- One colour per kind, as in the demo the user chose (luna-graph.md, "Colours"): the project's modules blue,
-- dependencies green, @std dim, the native mark ◆ purple, cycles red, warnings yellow; the tree's lines, paths and
-- relations dim, headings and sizes bold. Nothing is painted without a colour depth (a pipe, NO_COLOR, TERM=dumb).
local DIM = { dim = true }
local RED = { fg = "red" }
local STYLES = {
  lua = { fg = "bright_blue" },
  std = DIM,
  native = DIM,
  dependency = { fg = "green" },
}
local NATIVE = { fg = "magenta" }
local WARN = { fg = "yellow", bold = true }
local BOLD = { bold = true }

local function paint(text, spec, depth)
  if (depth or 0) == 0 or not spec or next(spec) == nil then return text end
  return color.paint(text, spec, depth)
end

-- The text cut to `columns` display columns (with an ellipsis), never inside a UTF-8 character.
local function fit(text, columns)
  columns = math.max(columns or 80, 1)
  if tty.width(text) <= columns then return text end
  return utf8.truncate(text, columns, "…") or text
end
tree.fit = fit

-- The name of a node as the tree shows it, without paint: `name [package] ◆`.
local function label(node)
  local text = node.display or node.id
  if node.kind == "dependency" and node.package then text = text .. " [" .. node.package .. "]" end
  if node.native then text = text .. " ◆" end
  return text
end
tree.label = label

-- What a node is besides its name, painted dim: `generated` (build.lua made it), `not fetched` (a
-- dependency whose tree is not on disk).
local function tags(node)
  local text = ""
  if node.generated then text = text .. " " .. t("generated") end
  if node.missing then text = text .. " " .. t("not fetched") end
  return text
end

local function columns_of(opts)
  return math.max(opts.width or 80, opts.sizes and 52 or 20)
end

-- The prefix of a line: the units of the branches above (four columns each) and the connector. Past
-- `budget` columns the first levels fold into `…(+N) `, so the label keeps its room.
local function prefix_of(units, connector, budget)
  local text = table.concat(units) .. connector
  if tty.width(text) <= budget then return text end
  local marker = ("…(+%d) "):format(#units)
  local keep = math.max(math.floor((budget - 4 - tty.width(marker)) / 4), 0)
  local folded = math.max(#units - keep, 0)
  return ("…(+%d) "):format(folded) .. table.concat(units, "", folded + 1) .. connector
end

-- Lines for a forest: `roots`, each with the ids `next_of` gives, the first time a node is met expanded and
-- later ones as `name ↑`; an edge that closes a cycle is `name ↺`. A node that lost what it leads to
-- (`--depth`) ends in `…`, but never a line that only refers to a node shown elsewhere.
local function forest(graph, roots, next_of, closing, opts, cut_field)
  local lines = {}
  local printed = {}
  local width = columns_of(opts)
  local reserve = opts.sizes and 26 or 0
  local budget = math.max(math.floor((width - reserve) / 2), 12)
  cut_field = cut_field or "cut"
  local function emit(prefix, id, mark)
    local node = graph.nodes[id]
    local base = label(node) .. (mark and (" " .. mark) or "")
    local tail = tags(node) .. ((not mark and node[cut_field]) and " …" or "")
    local room = math.max(width - tty.width(prefix) - reserve, 12)
    local shown = fit(base .. tail, room)
    local style = (mark == "↺" and RED) or (mark and DIM) or STYLES[node.kind]
    local painted
    if shown == base .. tail then
      -- whole: the name in its kind's colour, the native mark apart, the mark and the tags
      local name = node.display or node.id
      if node.kind == "dependency" and node.package then name = name .. " [" .. node.package .. "]" end
      painted = paint(name, style, opts.depth)
      if node.native then painted = painted .. " " .. paint("◆", mark and style or NATIVE, opts.depth) end
      if mark then painted = painted .. " " .. paint(mark, style, opts.depth) end
      if tail ~= "" then painted = painted .. paint(tail, DIM, opts.depth) end
    else
      painted = paint(shown, style, opts.depth)
    end
    local line = (prefix == "" and "" or paint(prefix, DIM, opts.depth)) ..
      (opts.wrap and opts.wrap(id, painted) or painted)
    if opts.sizes then
      local pad = math.max(width - reserve - tty.width(prefix) - tty.width(shown), 1)
      local own = (not mark) and sizes.text(node.own or 0) or ""
      local saves = (not mark) and sizes.text(node.saves or node.own or 0) or ""
      line = line .. (" "):rep(pad) .. paint(("%11s"):format(own), BOLD, opts.depth) .. " " ..
        paint(("%11s"):format(saves), BOLD, opts.depth)
    end
    lines[#lines + 1] = line
  end
  local function walk(id, units, stack)
    local children = next_of[id] or {}
    stack[id] = true
    for i, child in ipairs(children) do
      local last = i == #children
      local connector = last and "└── " or "├── "
      local prefix = prefix_of(units, connector, budget)
      if stack[child] and closing[id .. "\0" .. child] then
        emit(prefix, child, "↺")
      elseif printed[child] then
        emit(prefix, child, "↑")
      else
        printed[child] = true
        emit(prefix, child)
        units[#units + 1] = last and "    " or "│   "
        walk(child, units, stack)
        units[#units] = nil
      end
    end
    stack[id] = nil
  end
  for _, root in ipairs(roots) do
    if not printed[root] then
      printed[root] = true
      emit("", root)
      walk(root, {}, {})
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

-- The edges that close a cycle, as `from \0 to` (walking what each depends on) or, with `reverse`, as
-- `to \0 from` (walking what uses each).
local function closing_set(graph, reverse)
  local out = {}
  for _, edge in ipairs(graph.edges) do
    if edge.cycle then out[reverse and (edge.to .. "\0" .. edge.from) or (edge.from .. "\0" .. edge.to)] = true end
  end
  return out
end

local function footer(graph, opts, lines)
  local width = columns_of(opts)
  if #graph.cycles > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = paint(t("cycles") .. ":", { fg = "red", bold = true }, opts.depth)
    for _, path in ipairs(graph.cycles) do
      local names = {}
      for i, id in ipairs(path) do names[i] = graph.nodes[id].display or id end
      lines[#lines + 1] = paint(fit("  " .. table.concat(names, " → "), width), RED, opts.depth)
    end
  end
  if #(graph.warnings or {}) > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = paint(t("non-literal requires") .. ":", WARN, opts.depth)
    for _, warning in ipairs(graph.warnings) do lines[#lines + 1] = fit("  " .. warning, width) end
  end
  for _, id in ipairs(graph.order) do
    if graph.nodes[id].missing then
      lines[#lines + 1] = ""
      lines[#lines + 1] = fit(t("some dependencies are not fetched: luna tidy fetches them"), width)
      break
    end
  end
end

local function header(opts, lines)
  if not opts.sizes then return end
  local width = columns_of(opts)
  lines[#lines + 1] = paint((" "):rep(math.max(width - 26, 1)) .. ("%11s %11s"):format(t("own size"), t("if removed")),
    DIM, opts.depth)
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
  local lines = {}
  header(opts, lines)
  if graph.focus then
    local focus = graph.focus
    lines[#lines + 1] = paint(t("used by"), DIM, opts.depth)
    local before = forest(graph, { focus }, users, closing_set(graph, true), opts, "cut_up")
    -- the focus itself is the first line of each forest: the users hang under it
    if #before > 1 then
      for i = 2, #before do lines[#lines + 1] = before[i] end
    else
      lines[#lines + 1] = "  " .. t("nothing")
    end
    lines[#lines + 1] = ""
    local after = forest(graph, { focus }, uses, closing_set(graph), opts, "cut")
    lines[#lines + 1] = after[1]
    lines[#lines + 1] = paint(t("depends on"), DIM, opts.depth)
    if #after > 1 then
      for i = 2, #after do lines[#lines + 1] = after[i] end
    else
      lines[#lines + 1] = "  " .. t("nothing")
    end
  else
    for _, line in ipairs(forest(graph, roots_of(graph), uses, closing_set(graph), opts)) do lines[#lines + 1] = line end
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
    for i, id in ipairs(list) do out[i] = graph.nodes[id].display or id end
    table.sort(out)
    return table.concat(out, ", ")
  end
  local function size_of(id)
    local node = graph.nodes[id]
    return opts.sizes and ("  " .. paint(sizes.text(node.own or 0), BOLD, opts.depth)) or ""
  end
  local function block(title, list, relation, next_of)
    if #list == 0 then return end
    if #lines > 0 then lines[#lines + 1] = "" end
    lines[#lines + 1] = paint(("%s (%d)"):format(title, #list), { bold = true }, opts.depth)
    for _, id in ipairs(list) do
      local node = graph.nodes[id]
      local tail = tags(node) .. (node.cut and " …" or "")
      local size = size_of(id)
      local text = fit(label(node) .. tail, width - 2 - tty.width(tty.strip(size)))
      local head
      if node.native and text == label(node) .. tail then
        local name = label(node):sub(1, -5) -- without " ◆"
        head = "  " .. paint(name, STYLES[node.kind], opts.depth) .. " " .. paint("◆", NATIVE, opts.depth) ..
          paint(tail, DIM, opts.depth) .. size
      else
        head = "  " .. paint(text, STYLES[node.kind], opts.depth) .. size
      end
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
