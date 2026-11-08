-- `luna doc <name>` (internals/specs/luna-doc.md): one module, function, value,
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
  local kind, thing = model.find(m, entry.path, entry.kind)
  if kind == "module" then return md.module(thing, m) end
  if kind == "type" then return md.type(thing) end
  if kind == "item" then return md.item(thing, nil, nil, m.root) end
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

---The models `luna doc <name>` looks `name` up in, as loaders in lookup
---order (internals/specs/luna-doc.md, decision 44): @std's names (`@std.x`,
---`std.x`) are looked up in @std's model alone, a project's in the
---project's, and a bare name whose first part is a module of @std
---(`fs.read`) in the project's, then @std's. A model is built only when the
---lookup reaches it, so a name costs one model build (two for `fs.read`),
---known or not.
---@param name string
---@param opts {project: function, std: function, std_only?: boolean, std_modules: table<string, boolean>}
---@return function[] sources
function terminal.sources(name, opts)
  local first = name:match("^[^.:]+")
  local std_name = opts.std_only or first == "@std" or first == "std"
  local list = {}
  if not std_name then list[#list + 1] = opts.project end
  if std_name or opts.std_modules[first] then list[#list + 1] = opts.std end
  return list
end

---Writes the docs of `name` to `out`: true, or nil, a message and a code
---(E0711 when nothing has that name). `sources` are functions that return
---a model (or nil, a message and a code), called in order, each at most
---once and only if the earlier ones lack the name; the suggestion comes
---from the models they returned, never from a build of its own.
---@param name string
---@param opts {sources: function[], out: table}
---@return boolean? ok
---@return string? message
---@return string? code
function terminal.show(name, opts)
  local loaded = {}
  for _, source in ipairs(opts.sources) do
    local m, err, code = source()
    if not m then return nil, err, code end
    loaded[#loaded + 1] = m
    local entry = model.lookup(m, name)
    local text = entry and markdown_of(m, entry)
    if text then
      write(opts.out, text)
      return true
    end
  end
  local hint = model.suggest(loaded, name)
  return nil, t("nothing is documented as {name}{hint}", {
    name = name,
    hint = hint and t(" (did you mean {name}?)", { name = hint }) or "",
  }), "E0711"
end

---Writes everything the model `m` documents to `out` (`luna doc <file>…`):
---each module with its items in full, then each type with its methods.
---False when it documents nothing.
---@param m table
---@param opts {out: table}
---@return boolean ok
function terminal.show_files(m, opts)
  local function visible(item) return not item.private or m.private end
  local parts = {}
  for _, mod in ipairs(m.modules) do
    parts[#parts + 1] = md.module(mod, m)
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do
        if visible(item) then parts[#parts + 1] = md.item(item, nil, 2, m.root) end
      end
    end
  end
  for _, ty in ipairs(m.types) do
    parts[#parts + 1] = md.type(ty)
    for _, list in ipairs({ ty.methods, ty.metamethods }) do
      for _, item in ipairs(list) do
        if visible(item) then parts[#parts + 1] = md.item(item, nil, 2, m.root) end
      end
    end
  end
  if #parts == 0 then return false end
  write(opts.out, table.concat(parts, "\n"))
  return true
end

---Writes the modules of the model `m`, each with its summary, to `out`
---(`luna doc @std`): drawn on a terminal, as it is on a pipe.
---@param m table
---@param opts {out: table, title: string}
function terminal.show_index(m, opts)
  write(opts.out, md.overview(m, opts.title, t("Ask for one: `luna doc @std.fs.read`. All of luna's documentation, "
    .. "as a site: `luna --tour`.")))
end

return terminal
