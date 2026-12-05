-- luna doc's Markdown (internals/specs/luna-doc.md): a module, an item or a type
-- of the model as Markdown, which the terminal draws (luna doc <name>) and
-- --format md writes. `link(path)` turns a resolved name into a link
-- target, or nil to leave it as code.
local i18n = require("luna.cmd.lib.i18n")

-- The headings and labels luna adds follow the language of the documentation, not luna's
-- (internals/specs/luna-doc.md, decision 48): English until `md.use` says another.
local t = i18n.at("en")

local md = {}

---Sets the language of the headings and labels that follow: the documentation's (`m.language`, which is
---`[doc] language` for a project), English for @std.
---@param lang? string
function md.use(lang)
  t = i18n.at(lang or "en")
end

---The line that ends @std's index, in the language set by `md.use`.
---@return string
function md.std_hint()
  return t("Ask for one: `luna doc @std.fs.read`. All of luna's documentation, " .. "as a site: `luna --tour`.")
end

-- Inline code.
local function code(s)
  s = tostring(s)
  local fence = s:find("`", 1, true) and "``" or "`"
  return fence .. s .. fence
end

-- A doc text with its `` [`name`] `` links made links (or plain code).
local function with_links(text, links, link)
  if not text or text == "" then return "" end
  text = require("luna.cmd.doc.doctest").hide(text)
  -- `[text](name)`: a name of the docs gets its link, as on the site.
  text = text:gsub("(%[[^%]]+%])%(([^)%s]+)%)", function(label, target)
    if target:match("^%a[%w+.-]*:") or target:match("^[#./]") then return nil end
    local path = links and links[target]
    local href = path and link and link(path)
    return href and label .. "(" .. href .. ")" or nil
  end)
  return (text:gsub("%[`([^`%]]+)`%]", function(name)
    local target = links and links[name]
    local href = target and link and link(target)
    if href then return "[" .. code(name) .. "](" .. href .. ")" end
    return code(name)
  end))
end

-- Whether a signature follows luna's error convention: its last two
-- returns are `string?`, a message (`err`, `message`) and a `code`.
local function fails_by_convention(sig)
  local r = sig and sig.returns or {}
  local n = #r
  return n >= 2 and r[n].type == "string?" and r[n - 1].type == "string?" and r[n].name == "code"
    and (r[n - 1].name == "err" or r[n - 1].name == "message")
end

-- A kind's name in the reader's language (literal texts, for the
-- catalogs' check).
local function kind_name(kind)
  if kind == "function" then return t("function") end
  if kind == "method" then return t("method") end
  if kind == "value" then return t("value") end
  if kind == "field" then return t("field") end
  if kind == "class" then return t("class") end
  if kind == "alias" then return t("alias") end
  if kind == "enum" then return t("enum") end
  if kind == "program" then return t("program") end
  return t("module")
end

-- The codes a `code` return's description names in backticks.
local function codes_of(sig)
  local last = sig.returns[#sig.returns]
  local found = {}
  for name in (last.doc or ""):gmatch("`([%a_][%w_]*)`") do found[#found + 1] = code(name) end
  return found
end

-- The line under a title: kind, since, deprecation, source.
local function meta_line(kind, thing)
  local parts = { kind }
  if thing.since then parts[#parts + 1] = t("since {version}", { version = thing.since }) end
  if thing.file then parts[#parts + 1] = thing.file .. (thing.line and ":" .. thing.line or "") end
  if thing.doc_from then parts[#parts + 1] = t("docs from {type}", { type = thing.doc_from }) end
  if thing.version then parts[#parts + 1] = t("Lua {versions}", { versions = thing.version }) end
  if thing.generics then parts[#parts + 1] = "<" .. table.concat(thing.generics, ", ") .. ">" end
  return "*" .. table.concat(parts, " · ") .. "*"
end

-- A signature as a Lua block.
local function signature_block(sig)
  return "```lua\n" .. sig.label .. "\n```"
end

-- The parameters and returns of a signature, and its errors, under
-- headings `h` ("##", "###"…).
local function signature_sections(sig, out, h)
  if #sig.params > 0 then
    out[#out + 1] = h .. " " .. t("Parameters")
    local list = {}
    for _, p in ipairs(sig.params) do
      list[#list + 1] = "- " .. code(p.name) .. " " .. code(p.type or "any") .. (p.doc and " — " .. p.doc or "")
    end
    out[#out + 1] = table.concat(list, "\n")
  end
  if #sig.returns > 0 then
    out[#out + 1] = h .. " " .. t("Returns")
    local list = {}
    for _, r in ipairs(sig.returns) do
      list[#list + 1] = "- " ..
        (r.name and code(r.name) .. " " or "") .. code(r.type) .. (r.doc and " — " .. r.doc or "")
    end
    out[#out + 1] = table.concat(list, "\n")
  end
  local errors = md.errors(sig)
  if errors then
    out[#out + 1] = h .. " " .. t("Errors")
    out[#out + 1] = errors
  end
end

---The Errors text of a signature that follows luna's error convention
---(Markdown, its codes listed when the `code` return names them), or nil.
---@param sig table
---@param tr? table a translator (luna's by default)
---@return string?
function md.errors(sig, tr)
  local t = tr or t
  if not fails_by_convention(sig) then return nil end
  local listed = codes_of(sig)
  if #listed > 0 then
    return t("Returns nil, a message and a code: {codes}.", { codes = table.concat(listed, ", ") })
  end
  return t("Returns nil, a message and a code.")
end

-- Deprecation and "see also" lines.
local function notes(thing, out, link)
  if thing.deprecated then
    out[#out + 1] = "> **" .. t("Deprecated") .. "**"
      .. (type(thing.deprecated) == "string" and ": " .. with_links(thing.deprecated, thing.links, link) or "")
  end
  if thing.see then
    local list = {}
    for i, s in ipairs(thing.see) do list[i] = s:match("^%a+://") and s or code(s) end
    out[#out + 1] = t("See also: {names}", { names = table.concat(list, ", ") })
  end
end

---An item (a function, a method, a value, a field) as Markdown, its title
---a heading of `level` (1 by default; 2 inside its module's page).
---@param item table
---@param link? fun(path: string): string?
---@param level? integer
---@param root? string the project's root, for its `---@example` files
---@return string
function md.item(item, link, level, root)
  local h = ("#"):rep(level or 1)
  local out = { h .. " " .. code(item.path), meta_line(kind_name(item.kind), item) }
  if item.signature then out[#out + 1] = signature_block(item.signature) end
  if item.signature and item.signature.overloads then
    out[#out + 1] = "```lua\n" .. table.concat(item.signature.overloads, "\n") .. "\n```"
  end
  if item.type then out[#out + 1] = code(item.type) end
  if item.doc ~= "" then out[#out + 1] = with_links(item.doc, item.links, link) end
  -- Its ---@example files, as they are.
  for _, file in ipairs(item.examples or {}) do
    local text = root and require("@std.fs").read(root .. "/" .. file)
    if text then out[#out + 1] = code(file) .. "\n\n```lua\n" .. text:gsub("\n$", "") .. "\n```" end
  end
  if item.signature then signature_sections(item.signature, out, h .. "#") end
  notes(item, out, link)
  return table.concat(out, "\n\n") .. "\n"
end

-- A list of items, each with its summary.
local function listing(title, items, out, link)
  local list = {}
  for _, item in ipairs(items) do
    if not item.private then
      local name = link and link(item.path) and "[" .. code(item.path) .. "](" .. link(item.path) .. ")" or
        code(item.path)
      list[#list + 1] = "- " .. name .. ((item.summary or "") ~= "" and " — " .. item.summary or "")
    end
  end
  if #list == 0 then return end
  out[#out + 1] = "## " .. title
  out[#out + 1] = table.concat(list, "\n")
end

---A module as Markdown: its docs, its call when it is a function, and
---its items, types and values listed with their summaries.
---@param mod table
---@param m table the model (for the module's types)
---@param link? fun(path: string): string?
---@return string
function md.module(mod, m, link)
  local out = { "# " .. code(mod.name), meta_line(kind_name(mod.kind == "program" and "program" or "module"), mod) }
  if mod.call then out[#out + 1] = signature_block(mod.call) end
  if mod.doc ~= "" then out[#out + 1] = with_links(mod.doc, mod.links, link) end
  if mod.call then signature_sections(mod.call, out, "##") end
  if mod.topics then
    -- The author's groups, then what they leave out (Topics).
    local by_name, named = {}, {}
    local all = {}
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do
        all[#all + 1] = item
        by_name[item.path], by_name[tostring(item.name)] = item, item
      end
    end
    for _, topic in ipairs(mod.topics) do
      local items = {}
      for _, name in ipairs(topic.names) do
        local item = by_name[name] or by_name[mod.name .. "." .. name] or by_name[mod.name .. ":" .. name]
        if item and not named[item] then
          named[item] = true
          items[#items + 1] = item
        end
      end
      listing(topic.title, items, out, link)
    end
    local other = {}
    for _, item in ipairs(all) do
      if not named[item] then other[#other + 1] = item end
    end
    table.sort(other, function(a, b) return a.path < b.path end)
    listing(t("Other"), other, out, link)
  else
    listing(t("Functions"), mod.functions, out, link)
  end
  local types = {}
  for _, name in ipairs(mod.types) do
    for _, ty in ipairs(m.types) do
      if ty.name == name then types[#types + 1] = { path = ty.name, summary = ty.summary } end
    end
  end
  local reexports = {}
  for _, item in ipairs(mod.reexports or {}) do
    if not item.private then reexports[#reexports + 1] = "- " .. code(item.path) .. " = " .. code(item.reexport) end
  end
  if #reexports > 0 then
    out[#out + 1] = "## " .. t("Re-exports")
    out[#out + 1] = table.concat(reexports, "\n")
  end
  listing(t("Types"), types, out, link)
  if not mod.topics then listing(t("Values"), mod.values, out, link) end
  return table.concat(out, "\n\n") .. "\n"
end

---A type (a class, an alias, an enum) as Markdown.
---@param ty table
---@param link? fun(path: string): string?
---@return string
function md.type(ty, link)
  local out = { "# " .. code(ty.name), meta_line(kind_name(ty.kind), ty) }
  if ty.parents then
    local list = {}
    for i, p in ipairs(ty.parents) do list[i] = code(p) end
    out[#out + 1] = t("Extends {types}", { types = table.concat(list, ", ") })
  end
  if ty.alias then out[#out + 1] = "```lua\n" .. ty.alias .. "\n```" end
  if ty.doc ~= "" then out[#out + 1] = with_links(ty.doc, ty.links, link) end
  if ty.values then
    local list = {}
    for i, v in ipairs(ty.values) do
      list[i] = "- " .. code(v.name and (v.name .. (v.value and " = " .. v.value or "")) or v.value or "")
        .. (v.doc and " — " .. v.doc or "")
    end
    out[#out + 1] = "## " .. t("Values")
    out[#out + 1] = table.concat(list, "\n")
  end
  if ty.operators then
    local list = {}
    for i, operator in ipairs(ty.operators) do list[i] = "- " .. code(operator) end
    out[#out + 1] = "## " .. t("Operators")
    out[#out + 1] = table.concat(list, "\n")
  end
  local fields = {}
  for _, f in ipairs(ty.fields) do
    if not f.private then
      fields[#fields + 1] = "- " ..
        code(f.name) .. " " .. code(f.type or "any") .. (f.summary ~= "" and " — " .. f.summary or "")
        .. (f.from and " *(" .. t("from {type}", { type = f.from }) .. ")*" or "")
    end
  end
  if #fields > 0 then
    out[#out + 1] = "## " .. t("Fields")
    out[#out + 1] = table.concat(fields, "\n")
  end
  listing(t("Methods"), ty.methods, out, link)
  notes(ty, out, link)
  return table.concat(out, "\n\n") .. "\n"
end

---A model's modules (the programs first), each with its summary.
---@param m table
---@param title string
---@param hint? string the closing line (default: how to ask for one name)
---@return string
function md.overview(m, title, hint)
  local out = { "# " .. title }
  local programs, modules = {}, {}
  for _, mod in ipairs(m.modules) do
    local list = mod.kind == "program" and programs or modules
    list[#list + 1] = { path = mod.name, summary = mod.summary }
  end
  listing(t("Programs"), programs, out)
  listing(t("Modules"), modules, out)
  if #programs + #modules == 0 then out[#out + 1] = t("Nothing to document here yet.") end
  out[#out + 1] = hint or t("Ask for one: `luna doc <name>`.")
  return table.concat(out, "\n\n") .. "\n"
end

return md
