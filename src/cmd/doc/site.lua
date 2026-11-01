-- luna doc's site (docs/specs/luna-doc.md): the model as a directory of
-- static pages, from @std.template views (src/cmd/doc/site/*.lt, installed
-- in lib/luna/doc/) with the docs' Markdown rendered by luna.cmd.doc.html:
-- the home page (the README), guides (docs/*.md), a page per module and
-- per type with an anchor per item (its path), the index of every name,
-- the sources, and the search page. Pages sit at the site's root, the
-- sources under source/; every link is relative, so the site works from
-- any host or from the disk.
local fs = require("@std.fs")
local html = require("luna.cmd.doc.html")
local md = require("luna.cmd.doc.markdown")
local model = require("luna.cmd.doc.model")
local base_t = require("luna.cmd.lib.i18n")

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

-- The interface's texts, in the site's language.
local function labels(t)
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
    guides = t("Guides"),
    everything = t("Every documented name"),
    search_page = t("Search"),
    no_script = t("The search needs JavaScript; the index lists every name."),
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

-- The guides of `dir` (*.md, any depth, index.md aside): `{file, title,
-- order, page, body}` sorted by order then title.
local function guides_of(dir)
  local list = {}
  if not dir or not fs.is_dir(dir) then return list end
  for entry in fs.walk(dir, { hidden = false }) do
    if entry.type == "file" and entry.name:match("%.md$") then
      local rel = entry.path:sub(#dir + 2)
      if rel ~= "index.md" then
        local text = fs.read(entry.path) or ""
        local meta, body = require("@std.markdown").frontmatter(text)
        meta = type(meta) == "table" and meta or {}
        local title = type(meta.title) == "string" and meta.title or body:match("^#%s+([^\n]+)")
          or (rel:gsub("%.md$", ""))
        list[#list + 1] = {
          file = rel,
          title = title,
          order = type(meta.order) == "number" and meta.order or math.huge,
          page = "guide." .. rel:gsub("%.md$", ""):gsub("/", ".") .. ".html",
          body = body,
        }
      end
    end
  end
  table.sort(list, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.title < b.title
  end)
  return list
end

---The site of a model: `files` (`{[path] = text}`, every page) and
---`copies` (`{[path] = source file}`: the CSS, the script, the fonts, the
---project's logo, favicon and CSS). `opts`: `title`, `version`, `dir`
---(lib/luna/doc), `root` (the project's, for its files), `readme`,
---`guides` (a directory, absolute), `std` (@std's model, for links to
---it), `std_url`, `source` (a URL with `{path}` and `{line}`, else the
---site's source pages), `private`, `language`, and the look: `logo`,
---`favicon`, `accent`, `css`, `fonts` ("luna" or "system").
---@param m table
---@param opts table
---@return {files: table<string, string>, copies: table<string, string>}
function site.build(m, opts)
  local t = base_t.at(opts.language or "en")
  local L = labels(t)
  local v = views(opts.dir)
  local guides = guides_of(opts.guides)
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
  -- A path's link from the root: its page, and its anchor for an item.
  local function href(path)
    local page = owner[path]
    if page then return site.file_of(page) .. (page == path and "" or "#" .. path) end
    return nil
  end
  -- A name in the docs of `scope`: the project's, then @std's.
  local function resolver(scope)
    return function(name)
      local entry = model.lookup(m, name, scope)
      if entry and href(entry.path) then return href(entry.path) end
      local std = opts.std and model.lookup(opts.std, name)
      if std and opts.std_url then
        local mod = std.path:match("^(@std%.[%w_]+)") or std.path
        return (opts.std_url:gsub("/$", "")) .. "/" .. site.file_of(mod) .. "#" .. std.path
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
  local function visible(item)
    return not item.private or opts.private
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
        local url = s:match("^%a+://")
        local target = not url and resolve(s)
        list[i] = url and ('<a href="' .. html.escape(s) .. '">' .. html.escape(s) .. "</a>")
          or (target and ('<a class="mono" href="' .. html.escape(target) .. '">' .. html.escape(s) .. "</a>"))
          or ("<code>" .. html.escape(s) .. "</code>")
      end
      see = t("See also: {names}", { names = table.concat(list, ", ") })
    end
    local errors = item.signature and md.errors(item.signature, t)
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

  -- The sidebar: the guides, the programs, the modules, then the types
  -- of the page's module.
  local function nav(current, module_name)
    local guide_links, modules, programs, types = {}, {}, {}, {}
    for _, g in ipairs(guides) do
      guide_links[#guide_links + 1] = { href = g.page, text = g.title, current = g.page == current }
    end
    for _, mod in ipairs(m.modules) do
      local list = mod.kind == "program" and programs or modules
      list[#list + 1] = { href = site.file_of(mod.name), text = mod.name, mono = true, current = mod.name == current }
    end
    for _, ty in ipairs(m.types) do
      if module_name and ty.module == module_name then
        types[#types + 1] = { href = site.file_of(ty.name), text = ty.name, mono = true, current = ty.name == current }
      end
    end
    local groups = {}
    if #guide_links > 0 then groups[#groups + 1] = { title = L.guides, links = guide_links } end
    if #programs > 0 then groups[#groups + 1] = { title = L.programs, links = programs } end
    if #modules > 0 then groups[#groups + 1] = { title = L.modules, links = modules } end
    if #types > 0 then groups[#groups + 1] = { title = L.types, links = types } end
    return groups
  end

  local function rows(items, scope, link_of)
    local out = {}
    for _, item in ipairs(items) do
      if visible(item) then
        out[#out + 1] = {
          href = link_of and link_of(item) or "#" .. item.path,
          text = item.path,
          summary = raw(html.inline(item.summary or "", { resolve = resolver(scope) })),
          deprecated = item.deprecated and true or nil,
        }
      end
    end
    return out
  end

  local function page(title, current, module_name, body, toc, base)
    return v.layout({
      lang = opts.language or "en",
      base = base or "",
      title = title == opts.title and title or title .. " — " .. opts.title,
      site = {
        title = opts.title,
        version = opts.version,
        logo = opts.logo,
        favicon = opts.favicon or opts.logo,
        accent = opts.accent,
        fonts_system = opts.fonts == "system",
        css = opts.css,
      },
      L = L,
      nav = nav(current, module_name),
      toc = toc or {},
      body = raw(body),
    })
  end

  local files = {}

  -- A page per module.
  for _, mod in ipairs(m.modules) do
    local cards, toc, groups = {}, {}, {}
    local function group(id, title, items)
      local list = rows(items, mod.name)
      if #list == 0 then return end
      groups[#groups + 1] = { id = id, title = title, rows = list }
      toc[#toc + 1] = { href = "#" .. id, text = title }
      for _, item in ipairs(items) do
        if visible(item) then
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
    files[site.file_of(mod.name)] = page(mod.name, mod.name, mod.name, body, toc)
  end

  -- A page per type.
  for _, ty in ipairs(m.types) do
    local cards, toc, groups = {}, {}, {}
    local function group(id, title, items, with_cards)
      local list = rows(items, ty.name, not with_cards and function() return "#" .. id end or nil)
      if #list == 0 then return end
      groups[#groups + 1] = { id = id, title = title, rows = list }
      toc[#toc + 1] = { href = "#" .. id, text = title }
      for _, item in ipairs(with_cards and items or {}) do
        if visible(item) then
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
    files[site.file_of(ty.name)] = page(ty.name, ty.name, ty.module, body, toc)
  end

  -- A table of rows, as page.lt writes its groups.
  local function groups_html(groups)
    return v.page({ page = { crumbs = {}, name = "", kind = "", actions = {}, doc = "", groups = groups, cards = {} } })
      :gsub('^<div class="crumbs"></div>\n<div class="title">.-</div>\n<div class="doc"></div>\n', "")
  end

  -- The home page: the README (or the guides' index.md), then the modules.
  do
    local intro = opts.readme and fs.read(opts.readme)
      or (opts.guides and fs.read(opts.guides .. "/index.md")) or ("# " .. opts.title .. "\n")
    local _, intro_body = require("@std.markdown").frontmatter(intro)
    local groups, programs, modules = {}, {}, {}
    for _, mod in ipairs(m.modules) do
      local row = {
        href = site.file_of(mod.name),
        text = mod.name,
        summary = raw(html.inline(mod.summary or "", { resolve = resolver(nil) })),
      }
      if mod.kind == "program" then programs[#programs + 1] = row else modules[#modules + 1] = row end
    end
    if #programs > 0 then groups[#groups + 1] = { id = "programs", title = L.programs, rows = programs } end
    if #modules > 0 then groups[#groups + 1] = { id = "modules", title = L.modules, rows = modules } end
    local body = '<div class="doc">' .. html.render(intro_body, { resolve = resolver(nil) }) .. "</div>\n"
      .. groups_html(groups)
    files["index.html"] = page(opts.title, "index.html", nil, body)
  end

  -- The guides.
  for _, g in ipairs(guides) do
    local body = '<div class="doc">' .. html.render(g.body, { resolve = resolver(nil) }) .. "</div>\n"
    files[g.page] = page(g.title, g.page, nil, body)
  end

  -- Every name, A to Z.
  do
    local all = {}
    local function add(entry) all[#all + 1] = entry end
    for _, mod in ipairs(m.modules) do
      add({ path = mod.name, summary = mod.summary, link = site.file_of(mod.name) })
      for _, list in ipairs({ mod.functions, mod.values }) do
        for _, item in ipairs(list) do
          if visible(item) then
            add({ path = item.path, summary = item.summary, link = href(item.path), deprecated = item.deprecated })
          end
        end
      end
    end
    for _, ty in ipairs(m.types) do
      add({ path = ty.name, summary = ty.summary, link = site.file_of(ty.name) })
      for _, item in ipairs(ty.methods) do
        if visible(item) then
          add({ path = item.path, summary = item.summary, link = href(item.path), deprecated = item.deprecated })
        end
      end
    end
    table.sort(all, function(a, b)
      local x, y = a.path:lower():gsub("^@", ""), b.path:lower():gsub("^@", "")
      if x ~= y then return x < y end
      return a.path < b.path
    end)
    local letters, current = {}, nil
    for _, entry in ipairs(all) do
      local letter = entry.path:gsub("^@", ""):sub(1, 1):upper()
      if letter ~= current then
        current = letter
        letters[#letters + 1] = { id = "letter-" .. letter, title = letter, rows = {} }
      end
      local list = letters[#letters].rows
      list[#list + 1] = {
        href = entry.link,
        text = entry.path,
        deprecated = entry.deprecated and true or nil,
        summary = raw(html.inline(entry.summary or "", { resolve = resolver(nil) })),
      }
    end
    local toc = {}
    for _, l in ipairs(letters) do toc[#toc + 1] = { href = "#" .. l.id, text = l.title } end
    local body = '<div class="crumbs"><a href="index.html">' .. html.escape(opts.title) .. "</a> / "
      .. html.escape(L.index) .. '</div>\n<div class="title"><h1>' .. html.escape(L.everything) .. "</h1></div>\n"
      .. groups_html(letters)
    files["all.html"] = page(L.index, "all.html", nil, body, toc)
  end

  -- The search page (its results come from the script).
  files["search.html"] = page(L.search_page, "search.html", nil,
    '<div class="title"><h1>' .. html.escape(L.search_page) .. "</h1></div>\n"
    .. '<div id="results" role="region" aria-live="polite"></div>\n'
    ..
    "<noscript><p>" ..
    html.escape(L.no_script) .. ' <a href="all.html">' .. html.escape(L.index) .. "</a></p></noscript>\n")

  -- The sources, line by line, each line an anchor.
  if not opts.source then
    local seen = {}
    local function add_source(file)
      if not file or seen[file] then return end
      seen[file] = true
      local text = opts.root and fs.read(opts.root .. "/" .. file)
      if not text then return end
      local path = "source/" .. file .. ".html"
      local base = ("../"):rep(select(2, path:gsub("/", "")))
      local out = { '<div class="title"><h1>' .. html.escape(file) .. '</h1></div>\n<pre class="code lua source"><code>' }
      local lines = html.lua_lines((text:gsub("\n$", "")))
      for i, line in ipairs(lines) do
        out[#out + 1] = '<span class="line" id="L' .. i .. '"><a class="n" href="#L' .. i .. '">' .. i .. "</a>"
          .. line .. "</span>"
      end
      out[#out + 1] = "</code></pre>\n"
      files[path] = page(file, path, nil, table.concat(out), nil, base)
    end
    for _, mod in ipairs(m.modules) do add_source(mod.file) end
    for _, ty in ipairs(m.types) do add_source(ty.file) end
  end

  -- What is copied: luna's CSS, script and fonts, the project's files.
  local copies = {
    ["_luna/site.css"] = opts.dir .. "/site.css",
    ["_luna/site.js"] = opts.dir .. "/site.js",
  }
  if opts.fonts ~= "system" then
    for _, name in ipairs(fs.list(opts.dir .. "/fonts") or {}) do
      copies["_luna/fonts/" .. name] = opts.dir .. "/fonts/" .. name
    end
  end
  for _, key in ipairs({ "logo", "favicon", "css" }) do
    if opts[key] and opts.root then copies[opts[key]] = opts.root .. "/" .. opts[key] end
  end
  return { files = files, copies = copies }
end

---The pages of modules and types only (`site.build`'s files).
---@param m table
---@param opts table
---@return table<string, string>
function site.pages(m, opts)
  local out = {}
  for name, text in pairs(site.build(m, opts).files) do
    if not name:match("^source/") and name ~= "index.html" and name ~= "all.html" and name ~= "search.html"
      and not name:match("^guide%.") then
      out[name] = text
    end
  end
  return out
end

return site
