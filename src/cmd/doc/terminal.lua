-- `luna doc <name>` (docs/specs/luna-doc.md): one module, function, value,
-- type or method in the terminal, as `go doc` answers. The name is looked
-- up in the project's model, then in @std's; the answer is luna doc's
-- Markdown (luna.cmd.doc.markdown), drawn as `luna --explain` draws its
-- explanations, or written as it is on a pipe.
local md = require("luna.cmd.doc.markdown")
local model = require("luna.cmd.doc.model")
local t = require("luna.cmd.lib.i18n")

local terminal = {}

-- The Markdown of what `entry` names in `m`.
local function markdown_of(m, entry)
  local kind, thing = model.find(m, entry.path)
  if kind == "module" then return md.module(thing, m) end
  if kind == "type" then return md.type(thing) end
  if kind == "item" then return md.item(thing) end
  return nil
end

-- Writes Markdown to `out`: drawn on a terminal, as it is on a pipe.
local function write(out, text)
  local tty = require("@std.tty")
  if not tty.is_terminal(out) then
    out:write(text)
  else
    local columns = tty.size(out)
    local width = math.min(columns and columns > 0 and columns or 80, 100)
    out:write(require("luna.cmd.lib.markdown").render(text, { width = width, depth = tty.colors(out) }))
  end
end

---Writes the overview of model `m` (its programs and modules) to `out`.
---@param m table
---@param title string
---@param out table
function terminal.overview(m, title, out)
  write(out, md.overview(m, title))
end

---Writes the docs of `name` to `out`: true, or nil, a message and a code
---(E0711 when nothing has that name).
---@param name string
---@param opts {models: table[], out: table}
---@return boolean? ok
---@return string? message
---@return string? code
function terminal.show(name, opts)
  for _, m in ipairs(opts.models) do
    local entry = model.lookup(m, name)
    local text = entry and markdown_of(m, entry)
    if text then
      write(opts.out, text)
      return true
    end
  end
  local hint = model.suggest(opts.models, name)
  return nil, t("nothing is documented as {name}{hint}", {
    name = name,
    hint = hint and t(" (did you mean {name}?)", { name = hint }) or "",
  }), "E0711"
end

return terminal
