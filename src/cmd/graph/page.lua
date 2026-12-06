-- The "Module graph" page of a project's site (luna doc, internals/specs/luna-graph.md): the SVG and the
-- tree as text, from the project's entry. The names link to the documentation pages of the modules that
-- have one. Nothing here runs a program or the build script: the modules build.lua made last time are
-- read from `.luna/build/`.
local fs = require("@std.fs")
local model = require("luna.cmd.graph.model")
local svg = require("luna.cmd.graph.svg")
local tree = require("luna.cmd.graph.tree")
local config = require("luna.cmd.lib.config")

local page = {}

local function generated_modules(root)
  local out = {}
  local dir = root .. "/.luna/build/modules"
  for _, name in ipairs(fs.list(dir) or {}) do
    local module = name:match("^(.+)%.lua$")
    if module then out[module] = dir .. "/" .. name end
  end
  return out
end

local function escape(text)
  return svg.escape(text)
end

---The graph of a project's entry for its site, or nil when it has no Lua entry or does not resolve.
---@param root string the project's root
---@param opts {href?: fun(id: string): string?}  where a module's documentation is, if it has one
---@return {svg: string, tree: string, modules: integer}?
function page.build(root, opts)
  opts = opts or {}
  local project = config.load(root)
  if not project or not project.build.entry then return nil end
  local entry = root .. "/" .. project.build.entry
  if not fs.is_file(entry) then return nil end
  local lock = require("luna.cmd.deps.lock").read(root)
  -- the dependencies whose trees are not on disk are nodes, never fetched
  local absent = lock and lock.exists and not require("luna.internal").mirror_valid(root) and model.lock_modules(lock)
  local program = require("luna.cmd.build.resolve").program(entry, generated_modules(root), {},
    { root = root, absent = absent or nil })
  if not program then return nil end
  local graph = model.collapse(model.build(program, { lock = lock }))
  -- the ids travel by number: a name may hold any byte, and the markers are control characters
  local ids = {}
  local lines = tree.lines(graph, {
    depth = 0,
    width = 100,
    wrap = function(id, text)
      ids[#ids + 1] = id
      return "\1" .. #ids .. "\2" .. text .. "\3"
    end,
  })
  local out = {}
  for _, line in ipairs(lines) do
    local html, at = {}, 1
    while true do
      local from, to, number, text = line:find("\1(%d+)\2(.-)\3", at)
      if not from then break end
      html[#html + 1] = escape(line:sub(at, from - 1))
      local href = opts.href and opts.href(ids[tonumber(number)])
      html[#html + 1] = href and ('<a href="%s">%s</a>'):format(escape(href), escape(text)) or escape(text)
      at = to + 1
    end
    html[#html + 1] = escape(line:sub(at))
    out[#out + 1] = table.concat(html)
  end
  return {
    svg = svg.render(graph, { layout = "down", style = "box", href = opts.href }),
    tree = table.concat(out, "\n"),
    modules = #graph.order,
  }
end

return page
