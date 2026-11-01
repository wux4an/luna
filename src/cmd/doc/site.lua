-- luna doc's site (docs/specs/luna-doc.md): the model as HTML pages, from
-- @std.template views (src/cmd/doc/site/*.lt, installed in lib/luna/doc/)
-- with the docs' Markdown rendered by luna.cmd.doc.html. Pages are flat
-- files at the site's root, named after their module or type, with an
-- anchor per item (its path).
local html = require("luna.cmd.doc.html")
local md = require("luna.cmd.doc.markdown")
local model = require("luna.cmd.doc.model")
local t = require("luna.cmd.lib.i18n")

local site = {}

-- HTML handed to a view: written with `<%- %>` there, as it is.
local function raw(s)
  return s
end

---The page of a module or a type (`@std.fs` -> `std.fs.html`).
---@param name string
---@return string
function site.file_of(name)
  return (name:gsub("^@", ""):gsub("[^%w%._-]", "_")) .. ".html"
end

-- The interface's texts (the site's language is luna's catalogs').
local function labels()
  return {
    skip = t("Skip to the content"),
    menu = t("Menu"),
    search = t("Search the documentation"),
    search_hint = t("Search names, text or signatures (string -> integer)"),
    site = t("Site"),
    index = t("Index"),
    to_dark = t("Switch to the dark theme"),
    to_light = t("Switch to the light theme"),
    contents = t("Contents"),
    on_this_page = t("Contents of this page"),
    copy_link = t("copy the link"),
    deprecated = t("Deprecated"),
    parameter = t("Parameter"),
    type = t("Type"),
    description = t("Description"),
    returns = t("Returns"),
    errors = t("Errors"),
    source = t("source"),
    modules = t("Modules"),
    types = t("Types"),
    programs = t("Programs"),
    functions = t("Functions"),
    values = t("Values"),
    methods = t("Methods"),
    fields = t("Fields"),
    metamethods = t("Metamethods"),
    module = t("module"),
    class = t("class"),
    alias = t("alias"),
    enum = t("enum"),
    program = t("program"),
  }
end

-- The compiled views, from the install.
local function views(dir)
  local template = require("@std.template")
  local out = {}
  for _, name in ipairs({ "layout", "item", "page" }) do
    out[name] = assert(template.compile_file(dir .. "/" .. name .. ".lt"))
  end
  return out
end

---The pages of a model: `{[file] = html}` for every module and type.
---`opts`: `title`, `version`, `dir` (lib/luna/doc), `std` (@std's model,
---for links to it), `std_url` (where they go), `source` (a URL with
---`{path}` and `{line}`, else the site's source pages), `private`,
---`language`, the site's look (`logo`, `favicon`, `accent`, `css`,
---`fonts_system`).
---@param m table
---@param opts table
---@return table<string, string>
function site.pages(m, opts)
  local L = labels()
  local v = views(opts.dir)
  local owner = {}
  for _, mod in ipairs(m.modules) do
    owner[mod.name] = mod.name
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do owner[item.path] = mod.name end
    end
  end
  for _, ty in ipairs(m.types) do
    owner[ty.name] = ty.name
    for _, list in ipairs({ ty.fields, ty.methods, ty.metamethods }) do
      for _, item in ipairs(list) do owner[item.path] = ty.name end
    end
  end
  -- A path's link: its page, and its anchor for an item.
  local function href(path)
    local page = owner[path]
    if page then return site.file_of(page) .. (page == path and "" or "#" .. path) end
    return nil
  end
  -- A name in the docs of `scope`: the project's, then @std's.
  local function resolver(scope)
    return function(name)
      local entry = model.lookup(m, name, scope)
      if entry then return href(entry.path) end
      local std = opts.std and model.lookup(opts.std, name)
      if std and opts.std_url then
        return opts.std_url:gsub("/$", "") .. "/" .. site.file_of(std.path:match("^(@std%.[%w_]+)") or std.path)
          .. "#" .. std.path
      end
      return nil
    end
  end
  local function source_of(thing)
    if not thing.file then return nil end
    local line = thing.line or 1
    if opts.source then
      return { href = (opts.source:gsub("{path}", thing.file):gsub("{line}", tostring(line))), text = L.source }
    end
    return { href = "source/" .. thing.file .. ".html#L" .. line, text = L.source }
  end

  local function card(item, scope)
    local resolve = resolver(scope)
    local badges = {}
    if item.since then badges[#badges + 1] = { text = t("since {version}", { version = item.since }) } end
    if item.deprecated then badges[#badges + 1] = { text = L.deprecated, class = "warn" } end
    if item.signature and item.signature.async then badges[#badges + 1] = { text = "async" } end
    if item.signature and item.signature.nodiscard then badges[#badges + 1] = { text = "nodiscard" } end
    if item.private then badges[#badges + 1] = { text = t("private") } end
    local see
    if item.see then
      local list = {}
      for i, s in ipairs(item.see) do
        local target = not s:match("^%a+://") and resolve(s)
        list[i] = s:match("^%a+://") and ('<a href="' .. html.escape(s) .. '">' .. html.escape(s) .. "</a>")
          or (target and ('<a class="mono" href="' .. html.escape(target) .. '">' .. html.escape(s) .. "</a>"))
          or ("<code>" .. html.escape(s) .. "</code>")
      end
      see = t("See also: {names}", { names = table.concat(list, ", ") })
    end
    local errors = item.signature and md.errors(item.signature)
    return v.item({
      item = {
        id = item.path,
        path = item.path,
        badges = badges,
        source = source_of(item),
        signature = item.signature and raw(html.lua(item.signature.label)) or nil,
        type = item.type,
        deprecated = type(item.deprecated) == "string" and raw(html.inline(item.deprecated, { resolve = resolve }))
          or (item.deprecated and raw("") or nil),
        doc = raw(html.render(item.doc, { resolve = resolve, heading = 3 })),
        params = item.signature and item.signature.params or {},
        returns = item.signature and item.signature.returns or {},
        errors = errors and raw(html.inline(errors)) or nil,
        see = see and raw(see) or nil,
      },
      L = L,
    })
  end

  -- The sidebar: the modules, then the types of the page's module.
  local function nav(current, module_name)
    local modules, programs, types = {}, {}, {}
    for _, mod in ipairs(m.modules) do
      local list = mod.kind == "program" and programs or modules
      list[#list + 1] = { href = site.file_of(mod.name), text = mod.name, mono = true, current = mod.name == current }
    end
    for _, ty in ipairs(m.types) do
      if ty.module == module_name then
        types[#types + 1] = { href = site.file_of(ty.name), text = ty.name, mono = true, current = ty.name == current }
      end
    end
    local groups = {}
    if #programs > 0 then groups[#groups + 1] = { title = L.programs, links = programs } end
    if #modules > 0 then groups[#groups + 1] = { title = L.modules, links = modules } end
    if #types > 0 then groups[#groups + 1] = { title = L.types, links = types } end
    return groups
  end

  local function rows(items, scope)
    local out = {}
    for _, item in ipairs(items) do
      if not item.private or opts.private then
        out[#out + 1] = {
          href = "#" .. item.path,
          text = item.path,
          summary = raw(html.inline(item.summary or "", { resolve = resolver(scope) })),
          deprecated = item.deprecated and true or nil,
        }
      end
    end
    return out
  end

  local function page(title, current, module_name, body, toc)
    return v.layout({
      lang = opts.language or "en",
      title = title .. " — " .. opts.title,
      site = {
        title = opts.title,
        version = opts.version,
        logo = opts.logo,
        favicon = opts.favicon,
        accent = opts.accent,
        fonts_system = opts.fonts_system,
        css = opts.css,
      },
      L = L,
      nav = nav(current, module_name),
      toc = toc,
      body = raw(body),
    })
  end

  local pages = {}
  for _, mod in ipairs(m.modules) do
    local cards, toc, groups = {}, {}, {}
    local function group(id, title, items)
      local list = rows(items, mod.name)
      if #list == 0 then return end
      groups[#groups + 1] = { id = id, title = title, rows = list }
      toc[#toc + 1] = { href = "#" .. id, text = title }
      for _, item in ipairs(items) do
        if not item.private or opts.private then
          cards[#cards + 1] = raw(card(item, mod.name))
          toc[#toc + 1] = { href = "#" .. item.path, text = item.path, mono = true }
        end
      end
    end
    group("functions", L.functions, mod.functions)
    group("values", L.values, mod.values)
    group("metamethods", L.metamethods, mod.metamethods)
    local type_rows = {}
    for _, name in ipairs(mod.types) do
      for _, ty in ipairs(m.types) do
        if ty.name == name then
          type_rows[#type_rows + 1] = {
            href = site.file_of(ty.name),
            text = ty.name,
            summary = raw(html.inline(ty.summary or "", { resolve = resolver(mod.name) })),
          }
        end
      end
    end
    if #type_rows > 0 then
      groups[#groups + 1] = { id = "types", title = L.types, rows = type_rows }
      toc[#toc + 1] = { href = "#types", text = L.types }
    end
    local source = source_of(mod)
    local body = v.page({
      page = {
        crumbs = { { href = "index.html", text = opts.title }, { href = "", text = mod.name } },
        name = mod.name,
        kind = L[mod.kind == "program" and "program" or "module"],
        actions = source and { source } or {},
        doc = raw(html.render(mod.doc, { resolve = resolver(mod.name), heading = 1 })),
        call = mod.call and raw(card({
          path = mod.name,
          kind = "function",
          signature = mod.call,
          doc = "",
          file = mod.file,
          line = 1,
        }, mod.name)) or nil,
        groups = groups,
        cards = cards,
      },
    })
    pages[site.file_of(mod.name)] = page(mod.name, mod.name, mod.name, body, toc)
  end
  for _, ty in ipairs(m.types) do
    local cards, toc, groups = {}, {}, {}
    local function group(id, title, items, with_cards)
      local list = rows(items, ty.name)
      if #list == 0 then return end
      -- Without cards (fields), a row links to its section.
      if not with_cards then
        for _, row in ipairs(list) do row.href = "#" .. id end
      end
      groups[#groups + 1] = { id = id, title = title, rows = list }
      toc[#toc + 1] = { href = "#" .. id, text = title }
      for _, item in ipairs(with_cards and items or {}) do
        if not item.private or opts.private then
          cards[#cards + 1] = raw(card(item, ty.name))
          toc[#toc + 1] = { href = "#" .. item.path, text = item.path, mono = true }
        end
      end
    end
    group("fields", L.fields, ty.fields, false)
    group("methods", L.methods, ty.methods, true)
    group("metamethods", L.metamethods, ty.metamethods, true)
    local lede
    if ty.parents then
      local list = {}
      for i, p in ipairs(ty.parents) do
        local target = resolver(ty.module)(p)
        list[i] = target and ('<a class="mono" href="' .. html.escape(target) .. '">' .. html.escape(p) .. "</a>")
          or ("<code>" .. html.escape(p) .. "</code>")
      end
      lede = t("Extends {types}", { types = table.concat(list, ", ") })
    end
    local source = source_of(ty)
    local body = v.page({
      page = {
        crumbs = { { href = "index.html", text = opts.title }, { href = site.file_of(ty.module), text = ty.module },
          { href = "", text = ty.name } },
        name = ty.name,
        kind = L[ty.kind] or ty.kind,
        actions = source and { source } or {},
        lede = lede and raw(lede) or nil,
        doc = raw(html.render(ty.doc, { resolve = resolver(ty.name), heading = 1 })
          .. (ty.alias and ('<pre class="code lua"><code>' .. html.lua(ty.alias) .. "</code></pre>") or "")),
        groups = groups,
        cards = cards,
      },
    })
    pages[site.file_of(ty.name)] = page(ty.name, ty.name, ty.module, body, toc)
  end
  return pages
end

return site
