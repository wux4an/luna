-- luna doc's site (internals/specs/luna-doc.md): the model as a directory of
-- static pages, from @std.template views (src/cmd/doc/site/*.lt, installed
-- in lib/luna/doc/) with the docs' Markdown rendered by luna.cmd.doc.html:
-- the home page (the README), guides (docs/*.md), a page per module and
-- per type with an anchor per item (its path), the index of every name,
-- the sources, and the search page. Pages sit at the site's root, the
-- sources under source/; every link is relative, so the site works from
-- any host or from the disk.
local fs = require("@std.fs")
local guide_files = require("luna.cmd.doc.guides")
local html = require("luna.cmd.doc.html")
local md = require("luna.cmd.doc.markdown")
local model = require("luna.cmd.doc.model")
local base_t = require("luna.cmd.lib.i18n")

local site = {}

-- HTML handed to a view: written with `<%- %>` there, as it is.
local function raw(s)
  return s
end

-- The names (as `file_of` spells them, in lower case) that two or more pages of the site would share on a file system
-- that does not tell `User` from `user` (Windows, macOS): set by each `site.build`.
local folded

---The page of a module or a type (`@std.fs` -> `std.fs.html`).
---@param name string
---@return string
function site.file_of(name)
  local base = name:gsub("^@", ""):gsub("[^%w%._-]", "_")
  -- A name with capitals that another name differs from only by them keeps its capitals and gets `.case`.
  if folded and folded[base:lower()] and base ~= base:lower() then base = base .. ".case" end
  -- A module named like a page of the site's own (`src/search.lua`) gets
  -- a page of its own name, `search.module.html`.
  if base == "index" or base == "all" or base == "modules" or base == "search" or base:match("^guide%.") or base:match("^llms") then
    base = base .. ".module"
  end
  return base .. ".html"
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
    other = t("Other"),
    reexports = t("Re-exports"),
    operators = t("Operators"),
    found_in_code = t("Found in the code"),
    copy_markdown = t("copy as Markdown"),
    mentioned_in = t("Mentioned in:"),
    module = t("module"),
    class = t("class"),
    alias = t("alias"),
    enum = t("enum"),
    program = t("program"),
    guides = t("Guides"),
    everything = t("Every documented name"),
    search_page = t("Search"),
    module_graph = t("The module graph"),
    as_tree = t("As a tree"),
    language = t("Language"),
    untranslated = t("This page is not translated yet."),
    no_script = t("The search needs JavaScript; the index lists every name."),
    no_results = t("Nothing matches the search."),
    kinds = {
      ["function"] = t("function"),
      method = t("method"),
      value = t("value"),
      field = t("field"),
      module = t("module"),
      class = t("class"),
      alias = t("alias"),
      enum = t("enum"),
      program = t("program"),
      guide = t("guide"),
    },
  }
end

-- The compiled views, from the install.
local function views(dir, k, ka)
  local template = require("@std.template")
  local out = {}
  for _, name in ipairs({ "layout", "item", "page" }) do
    out[name] = assert(template.compile_file(dir .. "/" .. name .. ".lt", {
      helpers = { wbr = html.breakable, k = k, ka = ka },
    }))
  end
  return out
end

-- The interface's texts that are not in `labels`, as templates (`{name}` is
-- where a value goes): what a deploy site's catalogs hold beside them.
local function extras(t)
  return {
    since = t("since {version}"),
    private = t("private"),
    docs_from = t("docs from {type}"),
    lua_versions = t("Lua {versions}"),
    see_also = t("See also: {names}"),
    extends = t("Extends {types}"),
    errors_codes = t("Returns nil, a message and a code: {codes}."),
    errors_plain = t("Returns nil, a message and a code."),
  }
end

-- The groups of a page whose title is an interface text (`key` in the catalog).
local GROUP_KEYS = {
  functions = true,
  values = true,
  metamethods = true,
  other = true,
  reexports = true,
  types = true,
  fields = true,
  methods = true,
  operators = true,
  programs = true,
  modules = true,
}

-- A text with `{name}` placeholders as HTML for the browser to translate: each value (HTML
-- already) in an element named for it, which the script moves into the translation.
local function marked(text, args)
  return (html.escape(text):gsub("{(%w+)}", function(name)
    if args[name] == nil then return nil end
    return '<span data-i18n-arg="' .. name .. '">' .. args[name] .. "</span>"
  end))
end

-- Plain text of Markdown, or of a parsed node (for the search index): no
-- markup, no code blocks, one line.
local function plain_text(source)
  local out = {}
  local function walk(node)
    if node.type == "code_block" then return end
    if node.text then out[#out + 1] = node.text end
    for _, child in ipairs(node) do walk(child) end
    if node.type == "paragraph" or node.type == "heading" or node.type == "item" then out[#out + 1] = " " end
  end
  walk(type(source) == "table" and source or require("@std.markdown").parse(source or ""))
  return (table.concat(out):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- A type as the search compares it: without spaces and outer parentheses
-- (`(string|nil)`, `(T)?` is `T?`; not `(a)|(b)`).
local function base_type(kind)
  local text = tostring(kind or "any"):gsub("%s", "")
  local optional = text:match("%?$") and "?" or ""
  local inner = optional == "?" and text:sub(1, -2) or text
  if inner:sub(1, 1) ~= "(" or inner:sub(-1) ~= ")" then return text end
  local depth = 0
  for i = 1, #inner - 1 do
    local c = inner:sub(i, i)
    if c == "(" then depth = depth + 1 elseif c == ")" then depth = depth - 1 end
    if depth == 0 then return text end
  end
  return inner:sub(2, -2) .. optional
end

---The search's ranking (internals/specs/luna-doc.md, Search): what each kind
---of match scores. The script reads it from the index, and the tests read
---it here: it is written once.
site.search_rules = {
  exact = 1000, -- the whole name, or its last segment (`read`, `fs.read`)
  prefix = 600, -- the start of the name or of its last segment
  segments = 500, -- prefixes of each segment, in order (`f.re` for `fs.read`)
  substring = 300, -- inside the name
  keyword = 400, -- an @keyword word
  summary = 120, -- a word of the summary
  text = 60, -- a word of the docs or of a guide's section
  signature = 800, -- every type of the query found by polarity
  near = 0.5, -- a near type match (`?`, a union, a parent class) counts this much
  extra_type = 40, -- taken off per type of a signature the query does not name
  module = 20, -- a module or a type over its items, on equal scores
  length = 1, -- taken off per character of the name, on equal matches
  limit = 50, -- results on the search page (8 in the box)
  split = 65536, -- bytes of words over which the words are split by first letter
}

-- A Lua value as JavaScript (keys sorted: the same bytes every build).
local function encode(value)
  local json = require("@std.json")
  if type(value) ~= "table" then return json.encode(value) end
  if value[1] ~= nil or next(value) == nil then
    local list = {}
    for i, v in ipairs(value) do list[i] = encode(v) end
    return "[" .. table.concat(list, ",") .. "]"
  end
  local keys = {}
  for k in pairs(value) do keys[#keys + 1] = k end
  table.sort(keys)
  local list = {}
  for i, k in ipairs(keys) do list[i] = json.encode(k) .. ":" .. encode(value[k]) end
  return "{" .. table.concat(list, ",") .. "}"
end

-- The words of a text, as the search's word index keys them.
local function words_of(text, out)
  out = out or {}
  -- (Letters past ASCII are word letters too: "función".)
  for word in text:lower():gmatch("[%w_\128-\255]+") do
    if #word >= 2 then out[word] = true end
  end
  return out
end

-- A word's first letter, as the browser's `charAt(0)` gives it: the whole UTF-8 character, never a lone byte (a part
-- named by half a character is no file name on macOS or Windows).
local function first_letter(word)
  return word:match("^[%z\1-\127\194-\244][\128-\191]*") or word:sub(1, 1)
end

---The name of a part's file: the hex of its letter's code point (`77` for `w`, `e9` for `é`), ASCII always,
---since a host may refuse any other file name (Netlify does). site.js builds the same name from `codePointAt(0)`.
---@param letter string
---@return string
local function shard_name(letter)
  local b = { letter:byte(1, 4) }
  local point
  if b[1] < 0x80 or #b == 1 then
    point = b[1]
  elseif b[1] < 0xE0 then
    point = (b[1] - 0xC0) * 64 + ((b[2] or 128) - 128)
  elseif b[1] < 0xF0 then
    point = (b[1] - 0xE0) * 4096 + ((b[2] or 128) - 128) * 64 + ((b[3] or 128) - 128)
  else
    point = (b[1] - 0xF0) * 262144 + ((b[2] or 128) - 128) * 4096 + ((b[3] or 128) - 128) * 64 + ((b[4] or 128) - 128)
  end
  return ("%x"):format(point)
end

---The search index of a site's `entries` (each `{n, k, h, s}`: name,
---kind, link, summary, and as they apply `i`/`o` (a function's parameter
---and return types), `w` (@keyword words), `x` (the docs' text), `d`
---(deprecated)), with `parents` (`{[type] = {parent…}}`) and `texts`
---(the kinds' names and the "no results" line, in the site's language). The index is
---JavaScript, never JSON: `<script>` tags load it, so the search works
---from the disk. `search/index.js` holds the entries (without their text),
---the rules and the parents; the words of the texts (`{[word] = {entry…}}`)
---go in it too, or, when they are more than `rules.split` bytes, in
---`search/words-<hex of the letter>.js`, loaded when a query has a word of that letter.
---@param entries table[]
---@param parents table<string, string[]>
---@param texts {kinds: table<string, string>, none: string}
---@return table<string, string>
function site.search_files(entries, parents, texts)
  local json = require("@std.json")
  local rules = site.search_rules
  -- The words: `{[letter] = {[word] = {entry…}}}`, entries counted from 0.
  local letters, size = {}, 0
  local rows = {}
  for id, e in ipairs(entries) do
    local found = words_of(e.x or "")
    local list = {}
    for word in pairs(found) do list[#list + 1] = word end
    table.sort(list)
    for _, word in ipairs(list) do
      local letter = first_letter(word)
      letters[letter] = letters[letter] or {}
      local ids = letters[letter][word]
      if not ids then
        ids = {}
        letters[letter][word] = ids
        size = size + #word + 4
      end
      ids[#ids + 1] = id - 1
      size = size + #tostring(id) + 1
    end
    local row = {}
    for _, key in ipairs({ "n", "k", "h", "s", "i", "o", "w", "d" }) do
      if e[key] ~= nil then row[#row + 1] = json.encode(key) .. ":" .. encode(e[key]) end
    end
    rows[id] = "{" .. table.concat(row, ",") .. "}"
  end
  local split = size > rules.split
  local files = {}
  local out = {
    "// luna doc's search index (generated).\n",
    "window.lunaSearch = window.lunaSearch || {};\n",
    "lunaSearch.rules = ", encode(rules), ";\n",
    "lunaSearch.parents = ", encode(parents), ";\n",
    "lunaSearch.texts = ", encode(texts), ";\n",
    "lunaSearch.entries = [\n", table.concat(rows, ",\n"), "\n];\n",
  }
  local names = {}
  for letter in pairs(letters) do names[#names + 1] = letter end
  table.sort(names)
  if split then
    out[#out + 1] = "lunaSearch.parts = " .. encode(names) .. ";\n"
    out[#out + 1] = "lunaSearch.words = {};\n"
    for _, letter in ipairs(names) do
      files["search/words-" .. shard_name(letter) .. ".js"] = "lunaSearch.words[" .. json.encode(letter) .. "] = "
        .. encode(letters[letter]) .. ";\n"
    end
  else
    out[#out + 1] = "lunaSearch.parts = [];\n"
    out[#out + 1] = "lunaSearch.words = " .. encode(letters) .. ";\n"
  end
  files["search/index.js"] = table.concat(out)
  return files
end

---The guides' part of a deploy site's search (internals/specs/tour-deploy.md): the entries of one
---language's guides and the words of their text (`{[letter] = {[word] = {entry…}}}`, entries counted
---from 0), `texts` as `search_files` takes them (the kinds' names and the "no results" line in that
---language). The script appends them to the shared index when that language is the reader's.
---@param lang string
---@param entries table[]
---@param texts {kinds: table<string, string>, none: string}
---@return string path
---@return string text
function site.guide_search(lang, entries, texts)
  local json = require("@std.json")
  local letters, rows = {}, {}
  for id, e in ipairs(entries) do
    local list = {}
    for word in pairs(words_of(e.x or "")) do list[#list + 1] = word end
    table.sort(list)
    for _, word in ipairs(list) do
      local letter = first_letter(word)
      letters[letter] = letters[letter] or {}
      letters[letter][word] = letters[letter][word] or {}
      local ids = letters[letter][word]
      ids[#ids + 1] = id - 1
    end
    local row = {}
    for _, key in ipairs({ "n", "k", "h", "s" }) do
      if e[key] ~= nil then row[#row + 1] = json.encode(key) .. ":" .. encode(e[key]) end
    end
    rows[id] = "{" .. table.concat(row, ",") .. "}"
  end
  local text = "// luna doc's search index of the guides in " .. lang .. " (generated).\n"
    .. "window.lunaSearch = window.lunaSearch || {};\nlunaSearch.guides = lunaSearch.guides || {};\n"
    .. "lunaSearch.guides[" .. json.encode(lang) .. "] = {texts:" .. encode(texts) .. ",words:" .. encode(letters)
    .. ",entries:[\n" .. table.concat(rows, ",\n") .. "\n]};\n"
  return "search/guides-" .. lang .. ".js", text
end

-- The site of a model in one language (`ctx`: `lang`, `default`, `languages`,
-- `scan` (luna.cmd.doc.guides), `calls`, `readmes`): `site.build` below
-- builds it once per language. Its paths are relative to that language's
-- directory, the root's or `<lang>/`; the assets are shared at the root.
local function build_language(m, opts, ctx)
  local lang, default = ctx.lang, ctx.default
  local up = lang == default and "" or "../"
  -- With `opts.share`, what is the same in every language (the sources, the
  -- Markdown of the reference, the inventory) is written once, at the root.
  local shared = opts.share and lang ~= default
  local t = base_t.at(lang)
  local L = labels(t)
  -- A deploy site (internals/specs/tour-deploy.md): the reference is written once, in the default
  -- language, its interface texts carrying `data-i18n` keys the browser translates; a translation
  -- holds only the guides and the home, and reaches the reference at the root (`up`).
  local deploy = opts.deploy and true or false
  local refpage = deploy and lang ~= default
  local marking = deploy and lang == default
  local ref_up = refpage and up or ""
  local function K(key)
    if marking and key then return ' data-i18n="' .. key .. '"' end
    return ""
  end
  -- A text of the interface in a page's own markup: marked, in a span, when the browser translates it.
  local function S(key, text)
    if not marking then return html.escape(text) end
    return "<span" .. K(key) .. ">" .. html.escape(text) .. "</span>"
  end
  local function KA(spec)
    if marking then return ' data-i18n-attr="' .. spec .. '"' end
    return ""
  end
  local v = views(opts.dir, K, KA)
  local guides = guide_files.list(ctx.scan, opts.guides, lang, default)
  -- The files that belong at the root whatever the language (a translation's search entries).
  local root_files = ctx.root_files
  -- In @std's docs a type's name is shown as its module's (`@std.fs.file`
  -- for the class `std.fs.file`); its anchors and pages keep the name.
  local is_std = false
  for _, mod in ipairs(m.modules) do
    if mod.name:match("^@std%.") then is_std = true end
  end
  local function shown(name)
    if is_std and type(name) == "string" then return (name:gsub("^std%.", "@std.")) end
    return name
  end
  -- A type as HTML: its names of the docs linked (shown as `shown` gives
  -- them), breaking only after their dots. Set once `resolver` exists.
  local type_html, type_pages
  -- Params or returns with their types as HTML.
  local function typed(list)
    local out = {}
    for i, entry in ipairs(list or {}) do
      out[i] = { name = entry.name, doc = entry.doc, optional = entry.optional, type = raw(type_html(entry.type or "")) }
    end
    return out
  end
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
    if page then return ref_up .. site.file_of(page) .. (page == path and "" or "#" .. path) end
    return nil
  end
  -- Where @std's names link: a relative `std_url` (a site next to this
  -- one) is reached from `<lang>/` by going up.
  local std_url = opts.std_url
  if std_url and not std_url:match("^%a[%w+.-]*:") and not std_url:match("^/") then std_url = up .. std_url end
  -- Other sites' names ([doc] links).
  local other_sites = require("luna.cmd.doc.links").resolver(opts.links)
  -- A name in the docs of `scope`: the project's, then @std's, then
  -- other sites'.
  local function resolver(scope)
    return function(name)
      local entry = model.lookup(m, name, scope)
      if entry and href(entry.path) then return href(entry.path) end
      local std = opts.std and model.lookup(opts.std, name)
      if std and std_url then
        local mod = std.path:match("^(@std%.[%w_]+)") or std.path
        return (std_url:gsub("/$", "")) .. "/" .. site.file_of(mod) .. "#" .. std.path
      end
      return (other_sites(name))
    end
  end
  type_html = function(ty)
    local resolve, out, at = resolver(nil), {}, 1
    -- A name in a type is a type first (`std.archive.tar.reader` is a
    -- class and a function).
    if not type_pages then
      type_pages = {}
      for _, t in ipairs(m.types) do type_pages[t.name] = site.file_of(t.name) end
    end
    for first, name, last in ty:gmatch("()([%a_][%w_.]*)()") do
      out[#out + 1] = html.escape(ty:sub(at, first - 1))
      local target = type_pages[name] or (name:find(".", 1, true) and resolve(name))
      local text = html.breakable(shown(name))
      out[#out + 1] = target and html.safe_href(target) and
        ('<a href="' .. html.escape(target) .. '">' .. text .. "</a>")
        or text
      at = last
    end
    out[#out + 1] = html.escape(ty:sub(at))
    return table.concat(out)
  end
  -- `[doc] source` with a file and a line (a path may hold a `%`).
  local function source_url(file, line)
    return (opts.source:gsub("{path}", function() return file end):gsub("{line}", function() return tostring(line) end))
  end
  local function source_of(thing)
    if not thing.file then return nil end
    local line = thing.line or 1
    if opts.source then
      return { href = source_url(thing.file, line), text = L.source, key = "source" }
    end
    return {
      href = (shared and up or "") .. "source/" .. thing.file .. ".html#L" .. line,
      text = L.source,
      key =
      "source",
    }
  end
  local function visible(item)
    return not item.private or opts.private
  end
  -- Where the items are used: calls in the examples and tests, guides
  -- that link to them (luna.cmd.doc.uses).
  local uses = require("luna.cmd.doc.uses")
  local calls = ctx.calls
  local mentions = uses.mentions(m, guides)
  local call_files = {}

  -- An item's docs and what they show besides their prose: its
  -- overloads, and its ---@example files.
  local function item_markdown(item)
    local parts = { item.doc or "" }
    local overloads = item.signature and item.signature.overloads
    if overloads then
      parts[#parts + 1] = "```lua\n" .. table.concat(overloads, "\n") .. "\n```"
    end
    for _, file in ipairs(item.examples or {}) do
      local text = opts.root and fs.read(opts.root .. "/" .. file)
      if text then parts[#parts + 1] = "`" .. file .. "`\n\n```lua\n" .. text:gsub("\n$", "") .. "\n```" end
    end
    return table.concat(parts, "\n\n")
  end

  local function card(item, scope)
    local resolve = resolver(scope)
    local badges = {}
    -- (In a deploy site's reference the texts with a value are marked: the browser puts the value in
    -- the translation.)
    local function badge(key, text, args, class)
      local plain = {}
      for name, value in pairs(args or {}) do plain[name] = html.escape(value) end
      if marking and args then
        badges[#badges + 1] = { key = key, html = raw(marked(text, plain)), class = class }
      elseif marking then
        badges[#badges + 1] = { key = key, text = t(text), class = class }
      else
        badges[#badges + 1] = { text = t(text, args), class = class }
      end
    end
    if item.since then badge("since", "since {version}", { version = item.since }) end
    if item.deprecated then badges[#badges + 1] = { text = L.deprecated, class = "warn", key = "deprecated" } end
    if item.signature and item.signature.async then badges[#badges + 1] = { text = "async" } end
    if item.signature and item.signature.nodiscard then badges[#badges + 1] = { text = "nodiscard" } end
    if item.private then badge("private", "private") end
    if item.doc_from then badge("docs_from", "docs from {type}", { type = item.doc_from }) end
    if item.version then badge("lua_versions", "Lua {versions}", { versions = item.version }) end
    if item.generics then badges[#badges + 1] = { text = "<" .. table.concat(item.generics, ", ") .. ">" } end
    local see
    if item.see then
      local list = {}
      for i, s in ipairs(item.see) do
        local url = s:match("^%a+://") and html.safe_href(s)
        local target = not url and resolve(s)
        if target and not html.safe_href(target) then target = nil end
        list[i] = url and ('<a href="' .. html.escape(s) .. '">' .. html.escape(s) .. "</a>")
          or (target and ('<a class="mono" href="' .. html.escape(target) .. '">' .. html.escape(s) .. "</a>"))
          or ("<code>" .. html.escape(s) .. "</code>")
      end
      local names = table.concat(list, ", ")
      see = marking and marked("See also: {names}", { names = names }) or t("See also: {names}", { names = names })
    end
    local errors, errors_key
    if marking then
      -- The template and the codes, apart (the codes are for the browser to put in the translation).
      local text, codes
      local said = item.signature and md.errors(item.signature, function(message, args)
        text, codes = message, args and args.codes
        return message
      end)
      if said then
        errors_key = codes and "errors_codes" or "errors_plain"
        errors = marked(text, { codes = html.escape(codes or "") })
      end
    else
      errors = item.signature and md.errors(item.signature, t)
    end
    local found
    for _, call in ipairs(calls[item.path] or {}) do
      found = found or {}
      call_files[call.file] = true
      local href = opts.source and source_url(call.file, call.line)
        or ((shared and up or "") .. "source/" .. call.file .. ".html#L" .. call.line)
      found[#found + 1] = { href = href, where = call.file .. ":" .. call.line, code = raw(html.lua(call.code)) }
    end
    local mentioned
    for _, g in ipairs(mentions[item.path] or {}) do
      mentioned = mentioned or {}
      mentioned[#mentioned + 1] = { href = g.page, text = g.title }
    end
    return v.item({
      item = {
        id = item.path,
        path = shown(item.path),
        badges = badges,
        source = source_of(item),
        signature = item.signature and raw(html.signature(shown(item.signature.label))) or nil,
        type = item.type,
        deprecated = type(item.deprecated) == "string" and raw(html.inline(item.deprecated, { resolve = resolve }))
          or (item.deprecated and raw("") or nil),
        doc = raw(html.render(item_markdown(item), { resolve = resolve, heading = 3, id_prefix = item.path .. "-" })),
        params = typed(item.signature and item.signature.params),
        returns = typed(item.signature and item.signature.returns),
        errors = errors and raw(marking and errors or html.inline(errors)) or nil,
        errors_key = errors_key,
        see = see and raw(see) or nil,
        see_key = see and marking and "see_also" or nil,
        found = found,
        mentioned = mentioned,
      },
      L = L,
    })
  end

  -- The sidebar: the guides, the programs and the modules (a module's
  -- types are in its page's Types).
  local function nav(current)
    -- The guides: those at the top under "Guides", each directory a
    -- group of its own titled by its index.md, in its order (two levels).
    local guide_links, modules, programs = {}, {}, {}
    local sections, names = {}, {}
    for _, g in ipairs(guides) do
      -- (A guide the language does not translate is the root's page, in the default language.)
      local link = {
        href = (refpage and g.untranslated and up or "") .. g.page,
        text = g.title,
        current = g.page == current,
      }
      local section = g.file:match("^([^/]+)/")
      if section then
        if not sections[section] then
          sections[section] = { title = section, order = math.huge, links = {} }
          names[#names + 1] = section
        end
        local s = sections[section]
        if g.file == section .. "/index.md" then
          s.title, s.order = g.title, g.order
          s.key = marking and ("s." .. section) or nil
          table.insert(s.links, 1, link)
        else
          s.links[#s.links + 1] = link
        end
      else
        guide_links[#guide_links + 1] = link
      end
    end
    table.sort(names, function(a, b)
      if sections[a].order ~= sections[b].order then return sections[a].order < sections[b].order end
      return a < b
    end)
    for _, mod in ipairs(m.modules) do
      local list = mod.kind == "program" and programs or modules
      list[#list + 1] = {
        href = ref_up .. site.file_of(mod.name),
        text = mod.name,
        mono = true,
        current = mod.name == current,
      }
    end
    local groups = {}
    if #guide_links > 0 then groups[#groups + 1] = { title = L.guides, key = "guides", links = guide_links } end
    for _, name in ipairs(names) do
      groups[#groups + 1] = { title = sections[name].title, key = sections[name].key, links = sections[name].links }
    end
    -- (A deploy site's translation does not repeat the modules in every guide: the header's index lists them.)
    if #programs > 0 and not refpage then groups[#groups + 1] = { title = L.programs, key = "programs", links = programs } end
    if #modules > 0 and not refpage then groups[#groups + 1] = { title = L.modules, key = "modules", links = modules } end
    return groups
  end

  local function rows(items, scope, link_of)
    local out = {}
    for _, item in ipairs(items) do
      if visible(item) then
        out[#out + 1] = {
          href = link_of and link_of(item) or "#" .. item.path,
          text = shown(item.path),
          summary = raw(html.inline(item.summary or "", { resolve = resolver(scope) })),
          deprecated = item.deprecated and true or nil,
        }
      end
    end
    return out
  end

  -- A page's contents from its headings (html.render's `toc`): none below two.
  local function contents(toc)
    if #toc >= 2 then return toc end
    return nil
  end

  -- The project's module graph (graph/page.lua), drawn once for every language: nil without a Lua entry.
  if opts.graph == nil and opts.root and not opts.share then
    local documented = {}
    for _, mod in ipairs(m.modules) do documented[mod.name] = site.file_of(mod.name) end
    opts.graph = require("luna.cmd.graph.page").build(opts.root, {
      href = function(id) return documented[id] end,
    }) or false
  end
  local graph_view = opts.graph or nil

  -- A page of the site: `path` is its file inside the language's directory.
  local function page(path, title, current, module_name, body, toc, no_switch, stays)
    local base = ("../"):rep(select(2, path:gsub("/", "")))
    local top = base .. up
    -- The language switcher: the same page in each language. On a page of a deploy site's reference
    -- (`stays`) it changes the interface's language and stays; the link it has is the home of the
    -- language, for a reader without the script.
    local switch
    if #ctx.languages > 1 and not no_switch then
      local items = {}
      for i, code in ipairs(ctx.languages) do
        local href = top .. (code == default and "" or code .. "/") .. path
        if stays then
          href = code == default and (path:match("[^/]*$")) or top .. code .. "/index.html"
        elseif deploy and code ~= default and ctx.guide_files[path] and not ctx.translated[code][ctx.guide_files[path]] then
          -- (A guide this language does not translate stays the root's.)
          href = top .. path
        end
        items[i] = { code = code, name = guide_files.NAMES[code], href = href, current = code == lang or nil }
      end
      switch = { label = L.language, name = guide_files.NAMES[lang], items = items, stay = stays or nil }
    end
    return v.layout({
      lang = lang,
      data_lang = not deploy and lang ~= default and lang or nil,
      deploy = deploy or nil,
      base = base,
      top = top,
      directory = path:match("[^/]*$") == "index.html" or nil,
      ref = refpage and top or base,
      switch = switch,
      title = title == opts.title and title or title .. " — " .. opts.title,
      site = {
        title = opts.title,
        version = opts.version,
        logo = opts.logo,
        favicon = opts.favicon or opts.logo,
        accent = opts.accent,
        theme = require("luna.cmd.doc.theme").css(opts.theme),
        fonts_system = opts.fonts == "system",
        css = opts.css,
        graph = graph_view and L.module_graph or nil,
        v = deploy and "?v=LUNAV" or nil,
      },
      L = L,
      nav = nav(current, module_name),
      toc = toc or {},
      body = raw(body),
    })
  end

  local files = {}

  -- A page's .md beside its .html (the same name), for readers that are
  -- programs; its actions: the source and "copy as Markdown".
  local function md_of(name)
    return (site.file_of(name):gsub("%.html$", ".md"))
  end
  local function actions_of(source, name)
    local list = { { href = (shared and up or "") .. md_of(name), text = L.copy_markdown, copy = true, key = "copy_markdown" } }
    if source then table.insert(list, 1, source) end
    return list
  end

  -- The reference's pages: a translation of a deploy site has none (they are the root's).
  local reference_modules = refpage and {} or m.modules
  local reference_types = refpage and {} or m.types

  -- A page per module.
  for _, mod in ipairs(reference_modules) do
    -- The contents follow the page: the groups' tables, then the cards.
    local cards, toc, groups, card_toc = {}, {}, {}, {}
    local function group(id, title, items)
      local list = rows(items, mod.name)
      if #list == 0 then return end
      groups[#groups + 1] = { id = id, title = title, rows = list, key = GROUP_KEYS[id] and id or nil }
      toc[#toc + 1] = { href = "#" .. id, text = title }
      for _, item in ipairs(items) do
        if visible(item) then
          cards[#cards + 1] = raw(card(item, mod.name))
          card_toc[#card_toc + 1] = { href = "#" .. item.path, text = shown(item.path), mono = true }
        end
      end
    end
    if mod.topics then
      -- The author's groups, in their order; what they leave out, in
      -- "Other" (internals/specs/luna-doc.md, Topics).
      local named, by_path = {}, {}
      for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
        for _, item in ipairs(list) do by_path[item.path] = item end
      end
      for i, topic in ipairs(mod.topics) do
        local items = {}
        for _, name in ipairs(topic.names) do
          local entry = model.lookup(m, name, mod.name)
          local item = entry and by_path[entry.path]
          if item and not named[item] then
            named[item] = true
            items[#items + 1] = item
          end
        end
        group("topic-" .. i, topic.title, items)
      end
      local other = {}
      for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
        for _, item in ipairs(list) do
          if not named[item] then other[#other + 1] = item end
        end
      end
      table.sort(other, function(a, b) return a.path < b.path end)
      group("other", L.other, other)
    else
      group("functions", L.functions, mod.functions)
      group("values", L.values, mod.values)
      group("metamethods", L.metamethods, mod.metamethods)
    end
    -- Re-exports: a link to where each is documented.
    local reexport_rows = {}
    for _, item in ipairs(mod.reexports or {}) do
      if visible(item) then
        local target = resolver(mod.name)(item.reexport)
        local source = source_of(item)
        reexport_rows[#reexport_rows + 1] = {
          href = target or (source and source.href) or site.file_of(mod.name),
          text = item.path,
          summary = raw("= <code>" .. html.escape(item.reexport) .. "</code>"),
        }
      end
    end
    if #reexport_rows > 0 then
      groups[#groups + 1] = { id = "reexports", title = L.reexports, rows = reexport_rows, key = "reexports" }
      toc[#toc + 1] = { href = "#reexports", text = L.reexports }
    end
    local type_rows = {}
    for _, name in ipairs(mod.types) do
      for _, ty in ipairs(m.types) do
        if ty.name == name then
          type_rows[#type_rows + 1] = {
            href = site.file_of(ty.name),
            text = shown(ty.name),
            summary = raw(html.inline(ty.summary or "", { resolve = resolver(mod.name) })),
          }
        end
      end
    end
    if #type_rows > 0 then
      groups[#groups + 1] = { id = "types", title = L.types, rows = type_rows, key = "types" }
      toc[#toc + 1] = { href = "#types", text = L.types }
    end
    local source = source_of(mod)
    local body = v.page({
      page = {
        crumbs = { { href = "index.html", text = opts.title }, { href = "", text = mod.name } },
        name = mod.name,
        kind = L[mod.kind == "program" and "program" or "module"],
        kind_key = mod.kind == "program" and "program" or "module",
        actions = actions_of(source, mod.name),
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
    for _, entry in ipairs(card_toc) do toc[#toc + 1] = entry end
    files[site.file_of(mod.name)] = page(site.file_of(mod.name), mod.name, mod.name, mod.name, body, toc, nil, marking)
  end

  -- A page per type.
  for _, ty in ipairs(reference_types) do
    -- The contents follow the page: the groups' tables, then the cards.
    local cards, toc, groups, card_toc = {}, {}, {}, {}
    local function group(id, title, items, with_cards)
      local list = rows(items, ty.name, not with_cards and function() return "#" .. id end or nil)
      if #list == 0 then return end
      groups[#groups + 1] = { id = id, title = title, rows = list, key = GROUP_KEYS[id] and id or nil }
      toc[#toc + 1] = { href = "#" .. id, text = title }
      for _, item in ipairs(with_cards and items or {}) do
        if visible(item) then
          cards[#cards + 1] = raw(card(item, ty.name))
          card_toc[#card_toc + 1] = { href = "#" .. item.path, text = shown(item.path), mono = true }
        end
      end
    end
    -- An alias's or an enum's values, a class's operators: rows of their own.
    local function plain_rows(id, title, list)
      if #list == 0 then return end
      groups[#groups + 1] = { id = id, title = title, rows = list, key = GROUP_KEYS[id] and id or nil }
      toc[#toc + 1] = { href = "#" .. id, text = title }
    end
    local value_rows = {}
    for _, value in ipairs(ty.values or {}) do
      value_rows[#value_rows + 1] = {
        href = "#values",
        text = value.name and (value.name .. (value.value and " = " .. value.value or "")) or value.value or "",
        summary = raw(html.inline(value.doc or "", { resolve = resolver(ty.name) })),
      }
    end
    plain_rows("values", L.values, value_rows)
    local operator_rows = {}
    for _, operator in ipairs(ty.operators or {}) do
      operator_rows[#operator_rows + 1] = { href = "#operators", text = operator, summary = raw("") }
    end
    plain_rows("operators", L.operators, operator_rows)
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
      local types = table.concat(list, ", ")
      lede = marking and marked("Extends {types}", { types = types }) or t("Extends {types}", { types = types })
    end
    local source = source_of(ty)
    local body = v.page({
      page = {
        crumbs = { { href = "index.html", text = opts.title }, { href = site.file_of(ty.module), text = ty.module },
          { href = "", text = shown(ty.name) } },
        name = shown(ty.name),
        kind = L[ty.kind] or ty.kind,
        kind_key = L[ty.kind] and ty.kind or nil,
        actions = actions_of(source, ty.name),
        lede = lede and raw(lede) or nil,
        lede_key = lede and marking and "extends" or nil,
        doc = raw(html.render(ty.doc, { resolve = resolver(ty.name), heading = 1 })
          .. (ty.alias and ('<pre class="code lua"><code>' .. html.lua(ty.alias) .. "</code></pre>") or "")),
        groups = groups,
        cards = cards,
      },
    })
    for _, entry in ipairs(card_toc) do toc[#toc + 1] = entry end
    files[site.file_of(ty.name)] = page(site.file_of(ty.name), shown(ty.name), ty.name, ty.module, body, toc, nil,
      marking)
  end

  -- A table of rows, as page.lt writes its groups.
  local function groups_html(groups)
    return v.page({ page = { crumbs = {}, name = "", kind = "", actions = {}, doc = "", groups = groups, cards = {} } })
      :gsub('^<div class="crumbs"></div>\n<div class="title">.-</div>\n<div class="doc"></div>\n', "")
  end

  -- A link of guide `from` (a path in the guides' directory) to another
  -- of their .md files, `a.md` or `../b/c.md#part`: that guide's page
  -- (`ext` its extension, .html or .md); nil for any other link.
  local guide_page = {}
  for _, g in ipairs(guides) do guide_page[g.file] = (refpage and g.untranslated and up or "") .. g.page end
  guide_page["index.md"] = "index.html"
  local function md_link(from, ext)
    local inner = function(href)
      local file, anchor = href:match("^([^#?]*%.md)(#?.*)$")
      if not file or file:match("^/") then return nil end
      local parts = {}
      for part in (from:match("^(.*)/") or ""):gmatch("[^/]+") do parts[#parts + 1] = part end
      for part in file:gmatch("[^/]+") do
        if part == ".." then
          if #parts == 0 then return nil end
          parts[#parts] = nil
        elseif part ~= "." then
          parts[#parts + 1] = part
        end
      end
      local target = table.concat(parts, "/")
      -- (`next.es.md` is `next`'s page in this language, translated or not.)
      local page = guide_page[target] or guide_page[(guide_files.split(target))]
      if not page then return nil end
      if ext == ".md" then page = page:gsub("%.html$", ".md") end
      return page .. anchor
    end
    -- (A deploy site's translation reaches the root's llms*.txt, which it does not repeat.)
    if not refpage then return inner end
    return function(href)
      return inner(href) or (href:match("^llms[%w%-]*%.txt$") and up .. href) or nil
    end
  end

  -- A note on a page shown in its original language, for a reader of a
  -- translation.
  local function untranslated_note()
    return '<p class="notice untranslated" lang="' .. lang .. '">' .. html.escape(L.untranslated) .. "</p>\n"
  end

  -- The home page: the README (or the guides' index.md), then the modules.
  -- In another language, the file's translation when there is one.
  do
    local text, original
    local translated_readme = ctx.readmes[lang]
    if opts.readme then
      text = fs.read(translated_readme or opts.readme)
      original = lang ~= default and not translated_readme
    else
      local translated = lang ~= default and ctx.scan.translations[lang] and ctx.scan.translations[lang]["index.md"]
      text = opts.guides and fs.read(opts.guides .. "/" .. (translated or "index.md"))
      original = lang ~= default and text ~= nil and not translated
    end
    local intro = text or ("# " .. opts.title .. "\n")
    local _, intro_body = require("@std.markdown").frontmatter(intro)
    local groups, programs, modules = {}, {}, {}
    for _, mod in ipairs(m.modules) do
      local row = {
        href = ref_up .. site.file_of(mod.name),
        text = mod.name,
        summary = raw(html.inline(mod.summary or "", { resolve = resolver(nil) })),
      }
      if mod.kind == "program" then programs[#programs + 1] = row else modules[#modules + 1] = row end
    end
    if #programs > 0 then groups[#groups + 1] = { id = "programs", title = L.programs, rows = programs, key = "programs" } end
    if #modules > 0 then groups[#groups + 1] = { id = "modules", title = L.modules, rows = modules, key = "modules" } end
    local toc = {}
    local body = (original and untranslated_note() or "") ..
      '<div class="doc"' .. (original and (' lang="' .. default .. '"') or "") .. ">"
      .. html.render(intro_body, {
        resolve = resolver(nil),
        link = not opts.readme and md_link("index.md") or nil,
        toc = toc,
      })
      .. "</div>\n"
      .. groups_html(groups)
    files["index.html"] = page("index.html", opts.title, "index.html", nil, body, contents(toc))
  end

  -- The guides.
  for _, g in ipairs(guides) do
    -- (A deploy site's translation holds the guides it translates; the others are the root's.)
    if not (refpage and g.untranslated) then
      local toc = {}
      local body = (g.untranslated and untranslated_note() or "")
        .. '<div class="doc"' .. (g.untranslated and (' lang="' .. default .. '"') or "") .. ">" ..
        html.render(g.body, { resolve = resolver(nil), link = md_link(g.file), toc = toc }) .. "</div>\n"
      files[g.page] = page(g.page, g.title, g.page, nil, body, contents(toc))
    end
  end

  -- The module graph: the picture and the tree as text.
  if graph_view then
    local body = '<div class="crumbs"><a href="index.html">' .. html.escape(opts.title) .. "</a> / "
      .. html.escape(L.module_graph) ..
      '</div>\n<div class="title"><h1>' .. html.escape(L.module_graph) .. "</h1></div>\n"
      .. '<div class="graph" style="overflow-x:auto">' .. graph_view.svg .. "</div>\n"
      .. "<h2>" .. html.escape(L.as_tree) .. "</h2>\n<pre class=\"code\"><code>" .. graph_view.tree .. "</code></pre>\n"
    files["modules.html"] = page("modules.html", L.module_graph, "modules.html", nil, body, nil)
  end

  -- Every name, A to Z.
  if not refpage then
    local all = {}
    local function add(entry) all[#all + 1] = entry end
    for _, mod in ipairs(m.modules) do
      add({ path = mod.name, summary = mod.summary, link = site.file_of(mod.name) })
      for _, list in ipairs({ mod.functions, mod.values }) do
        for _, item in ipairs(list) do
          if visible(item) then
            add({ path = shown(item.path), summary = item.summary, link = href(item.path), deprecated = item.deprecated })
          end
        end
      end
    end
    for _, ty in ipairs(m.types) do
      add({ path = shown(ty.name), summary = ty.summary, link = site.file_of(ty.name) })
      for _, item in ipairs(ty.methods) do
        if visible(item) then
          add({ path = shown(item.path), summary = item.summary, link = href(item.path), deprecated = item.deprecated })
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
      .. S("index", L.index) .. '</div>\n<div class="title"><h1' .. K("everything") .. ">" .. html.escape(L.everything)
      .. "</h1></div>\n" .. groups_html(letters)
    files["all.html"] = page("all.html", L.index, "all.html", nil, body, toc, nil, marking)
  end

  -- The search index: every name, a function's types, the guides' text. A deploy site keeps the names
  -- in one index at the root and each language's guides in a file of their own (loaded on demand).
  do
    local entries = {}
    local guide_entries = deploy and {} or entries
    local function sig_types(sig)
      if not sig then return nil, nil end
      local ins, outs = {}, {}
      for _, p in ipairs(sig.params) do ins[#ins + 1] = base_type(p.type) end
      for _, r in ipairs(sig.returns) do outs[#outs + 1] = base_type(r.type) end
      return ins, outs
    end
    local function add_item(item, kind)
      if not visible(item) then return end
      local ins, outs = sig_types(item.signature)
      entries[#entries + 1] = {
        n = shown(item.path),
        k = kind,
        h = href(item.path),
        s = plain_text(item.summary),
        i = ins,
        o = outs,
        w = item.keywords,
        d = item.deprecated and 1 or nil,
        x = plain_text(item.doc),
      }
    end
    for _, mod in ipairs(reference_modules) do
      local ins, outs = sig_types(mod.call)
      entries[#entries + 1] = {
        n = mod.name,
        k = mod.kind == "program" and "program" or "module",
        h = site.file_of(mod.name),
        s = plain_text(mod.summary),
        i = ins,
        o = outs,
      }
      for _, item in ipairs(mod.functions) do add_item(item, item.kind) end
      for _, item in ipairs(mod.values) do add_item(item, "value") end
    end
    for _, ty in ipairs(reference_types) do
      entries[#entries + 1] = { n = shown(ty.name), k = ty.kind, h = site.file_of(ty.name), s = plain_text(ty.summary) }
      for _, item in ipairs(ty.methods) do add_item(item, item.kind) end
      for _, item in ipairs(ty.fields) do
        if visible(item) then
          entries[#entries + 1] = {
            n = shown(item.path),
            k = "field",
            h = site.file_of(ty.name) .. "#fields",
            s = plain_text(item.summary),
          }
        end
      end
    end
    for _, g in ipairs(guides) do
      -- A section per heading, with its text; the text before the first
      -- heading is the guide's own (left out when it is empty).
      local sections = { { title = g.title, anchor = "", nodes = { type = "document" } } }
      for _, node in ipairs(require("@std.markdown").parse(g.body)) do
        if node.type == "heading" then
          local title = plain_text(node)
          sections[#sections + 1] = { title = title, anchor = html.slug(title), nodes = { type = "document" } }
        else
          local nodes = sections[#sections].nodes
          nodes[#nodes + 1] = node
        end
      end
      for i, sec in ipairs(sections) do
        local body = plain_text(sec.nodes)
        if i > 1 or body ~= "" or #sections == 1 then
          guide_entries[#guide_entries + 1] = {
            n = sec.title,
            k = "guide",
            h = (deploy and lang ~= default and not g.untranslated and lang .. "/" or "") .. g.page
              .. (sec.anchor ~= "" and "#" .. sec.anchor or ""),
            s = sec.title ~= g.title and g.title or nil,
            x = sec.title .. " " .. body,
          }
        end
      end
    end
    local parents = {}
    for _, ty in ipairs(reference_types) do
      if ty.parents then parents[ty.name] = ty.parents end
    end
    local texts = { kinds = L.kinds, none = L.no_results }
    if deploy then
      local path, text = site.guide_search(lang, guide_entries, texts)
      root_files["_luna/" .. path] = text
    end
    if not refpage then
      for path, text in pairs(site.search_files(entries, parents, texts)) do files["_luna/" .. path] = text end
    end
  end

  -- Markdown beside the pages, llms.txt (the index of them) and
  -- llms-full.txt (all of it in one file). A deploy site's translations have none: they are for
  -- programs, which read the root's.
  if not refpage then
    local export = require("luna.cmd.doc.export")
    local md_files = export.markdown(m, opts.title, { file_of = md_of })
    local full = { md_files["index.md"] }
    local index = { "# " .. opts.title, "" }
    if opts.description then
      index[#index + 1] = "> " .. opts.description
      index[#index + 1] = ""
    end
    local function section(title, list)
      if #list == 0 then return end
      index[#index + 1] = "## " .. title
      index[#index + 1] = ""
      for _, line in ipairs(list) do index[#index + 1] = line end
      index[#index + 1] = ""
    end
    local guide_lines, module_lines, type_lines = {}, {}, {}
    for _, g in ipairs(guides) do
      local name = (g.page:gsub("%.html$", ".md"))
      local link = md_link(g.file, ".md")
      local body = require("luna.cmd.doc.doctest").hide(g.body):gsub("(%]%()([^)%s]+)%)", function(open, href)
        return open .. (link(href) or href) .. ")"
      end)
      files[name] = body
      full[#full + 1] = body
      guide_lines[#guide_lines + 1] = ("- [%s](%s)"):format(g.title, name)
    end
    for _, mod in ipairs(m.modules) do
      local name = md_of(mod.name)
      full[#full + 1] = md_files[name]
      module_lines[#module_lines + 1] = ("- [%s](%s)%s"):format(mod.name, (shared and up or "") .. name,
        (mod.summary or "") ~= "" and ": " .. mod.summary or "")
    end
    for _, ty in ipairs(m.types) do
      local name = md_of(ty.name)
      full[#full + 1] = md_files[name]
      type_lines[#type_lines + 1] = ("- [%s](%s)%s"):format(ty.name, (shared and up or "") .. name,
        (ty.summary or "") ~= "" and ": " .. ty.summary or "")
    end
    section(L.guides, guide_lines)
    section(L.modules, module_lines)
    section(L.types, type_lines)
    local reference = {}
    if shared then
      for _, mod in ipairs(m.modules) do reference[md_of(mod.name)] = true end
      for _, ty in ipairs(m.types) do reference[md_of(ty.name)] = true end
    end
    for name, text in pairs(md_files) do
      if not reference[name] then files[name] = text end
    end
    files["llms.txt"] = table.concat(index, "\n")
    files["llms-full.txt"] = table.concat(full, "\n\n")
  end

  -- The inventory: every public name and its page, for other sites'
  -- [doc] links (luna.cmd.doc.links).
  if not refpage then
    if not m.names then model.index(m) end
    local names = {}
    for name, entry in pairs(m.names) do
      local _, thing = model.find(m, entry.path)
      local target = href(entry.path)
      if target and not (thing and thing.private) then names[name] = target end
    end
    if not shared then files["_luna/links.js"] = require("luna.cmd.doc.links").inventory_js(names) end
  end

  -- The search page (its results come from the script).
  if not refpage then
    files["search.html"] = page("search.html", L.search_page, "search.html", nil,
      '<div class="title"><h1' .. K("search_page") .. ">" .. html.escape(L.search_page) .. "</h1></div>\n"
      .. '<div id="results" role="region" aria-live="polite"></div>\n'
      .. "<noscript><p>" .. S("no_script", L.no_script) .. ' <a href="all.html">' .. S("index", L.index)
      .. "</a></p></noscript>\n", nil, nil, marking)
  end

  -- The sources, line by line, each line an anchor.
  if not opts.source and not shared then
    local seen = {}
    local function add_source(file)
      if not file or seen[file] then return end
      seen[file] = true
      local text = opts.root and fs.read(opts.root .. "/" .. file)
      if not text then return end
      local path = "source/" .. file .. ".html"
      local out = { '<div class="title"><h1>' .. html.escape(file) .. '</h1></div>\n<pre class="code lua source'
      .. (deploy and " counted" or "") .. '"><code>' }
      local lines = html.lua_lines((text:gsub("\n$", "")))
      for i, line in ipairs(lines) do
        -- (A deploy site's numbers are drawn by the style: a link a line is a third of a source page.)
        out[#out + 1] = deploy and ('<span class="line" id="L' .. i .. '">' .. line .. "</span>")
          or ('<span class="line" id="L' .. i .. '"><a class="n" href="#L' .. i .. '">' .. i .. "</a>" .. line .. "</span>")
      end
      out[#out + 1] = "</code></pre>\n"
      files[path] = page(path, file, path, nil, table.concat(out), nil, opts.share and not deploy, marking)
    end
    for _, mod in ipairs(m.modules) do add_source(mod.file) end
    for _, ty in ipairs(m.types) do add_source(ty.file) end
    -- An item defined in another file than its module's or type's (a class whose methods are written in an
    -- internal part, as @std.http.context's) links to that file's lines.
    for _, mod in ipairs(m.modules) do
      for _, list in ipairs({ mod.functions, mod.values }) do
        for _, item in ipairs(list) do add_source(item.file) end
      end
    end
    for _, ty in ipairs(m.types) do
      for _, list in ipairs({ ty.methods, ty.fields }) do
        for _, item in ipairs(list) do
          if not item.from then add_source(item.file) end
        end
      end
    end
    -- The files of the calls shown (Found in the code), in their order.
    local list = {}
    for file in pairs(call_files) do list[#list + 1] = file end
    table.sort(list)
    for _, file in ipairs(list) do add_source(file) end
  end

  -- What is copied: luna's CSS, script and fonts, the project's files.
  local copies = {
    ["_luna/site.css"] = opts.dir .. "/site.css",
    ["_luna/site.js"] = opts.dir .. "/site.js",
  }
  if deploy then
    copies["_luna/i18n.js"] = opts.dir .. "/i18n.js"
    -- The catalogs of the interface's texts, one per language: what the pages' `data-i18n` keys
    -- name, the guides' titles (the sidebar and the links to the guides follow the reader's language).
    if lang == default then
      for _, code in ipairs(ctx.languages) do
        local ct = base_t.at(code)
        local out = {}
        for key, value in pairs(labels(ct)) do
          if type(value) == "string" then out[key] = value end
        end
        for key, value in pairs(extras(ct)) do out[key] = value end
        for _, g in ipairs(guide_files.list(ctx.scan, opts.guides, code, default)) do
          if not g.untranslated then
            out["g." .. g.page] = g.title
            local section = g.file:match("^([^/]+)/index%.md$")
            if section then out["s." .. section] = g.title end
          end
        end
        out["g.index.html"] = opts.title
        files["_luna/i18n/" .. code .. ".js"] = "// luna doc's interface texts in " .. code .. " (generated).\n"
          .. "window.lunaI18n = window.lunaI18n || {};\nlunaI18n[" .. require("@std.json").encode(code) .. "] = "
          .. encode(out) .. ";\n"
      end
    end
  end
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

-- What a deploy site adds once it is built: the version of its assets in the URLs the pages and
-- the scripts load them by (so a long cache is safe: a rebuilt asset has another URL), and the
-- files a static host reads (Netlify: `netlify.toml`, and `_headers` for a directory deployed
-- as it is).
local function deploy_files(built, opts)
  local sha = require("@std.crypto").sha256
  -- The fonts are versioned by their contents, through the stylesheet that names them (a font that
  -- changes under the same name would otherwise be served from a cache that never expires).
  local fonts = {}
  for path, source in pairs(built.copies) do
    if path:match("^_luna/fonts/") then fonts[#fonts + 1] = path .. " " .. sha(fs.read(source) or "") end
  end
  table.sort(fonts)
  local fonts_version = sha(table.concat(fonts, "\n")):sub(1, 10)
  local css = "_luna/site.css"
  local css_text = built.files[css] or (built.copies[css] and fs.read(built.copies[css]))
  if css_text and #fonts > 0 then
    built.files[css] = css_text:gsub("(url%(fonts/[^)%s?]+)%)", "%1?v=" .. fonts_version .. ")")
    built.copies[css] = nil
  end
  local lines = {}
  local assets = {}
  for path in pairs(built.files) do
    if path:match("^_luna/") then assets[#assets + 1] = path end
  end
  for path in pairs(built.copies) do
    if path:match("^_luna/") and not path:match("^_luna/fonts/") then assets[#assets + 1] = path end
  end
  table.sort(assets)
  for _, path in ipairs(assets) do
    local text = built.files[path] or fs.read(built.copies[path]) or ""
    lines[#lines + 1] = path .. " " .. sha(text)
  end
  local version = sha(table.concat(lines, "\n")):sub(1, 10)
  for path, text in pairs(built.files) do
    if path:match("%.html$") then built.files[path] = (text:gsub("%?v=LUNAV", "?v=" .. version)) end
  end
  built.files["netlify.toml"] = [==[
# Netlify's settings for this site (luna doc's deploy profile): publish this directory as it is.
# Every link is relative, so nothing is rewritten.
[build]
  publish = "."

# _luna/ is addressed by a version (?v=...) that changes with its contents: cache it for good.
[[headers]]
  for = "/_luna/*"
  [headers.values]
    Cache-Control = "public, max-age=31536000, immutable"

[[headers]]
  for = "/*.md"
  [headers.values]
    Content-Type = "text/markdown; charset=utf-8"

[[headers]]
  for = "/llms.txt"
  [headers.values]
    Content-Type = "text/plain; charset=utf-8"

[[headers]]
  for = "/llms-full.txt"
  [headers.values]
    Content-Type = "text/plain; charset=utf-8"
]==]
  built.files["_headers"] = [==[
/_luna/*
  Cache-Control: public, max-age=31536000, immutable
/*.md
  Content-Type: text/markdown; charset=utf-8
/llms.txt
  Content-Type: text/plain; charset=utf-8
/llms-full.txt
  Content-Type: text/plain; charset=utf-8
]==]
end

---The site of a model: `files` (`{[path] = text}`, every page) and
---`copies` (`{[path] = source file}`: the CSS, the script, the fonts, the
---project's logo, favicon and CSS). `opts`: `title`, `version`, `dir`
---(lib/luna/doc), `root` (the project's, for its files), `readme`,
---`guides` (a directory, absolute), `std` (@std's model, for links to
---it), `std_url`, `source` (a URL with `{path}` and `{line}`, else the
---site's source pages), `private`, `language`, and the look: `logo`,
---`favicon`, `accent`, `theme` ([doc.theme]), `css`, `fonts` ("luna" or "system").
---With `deploy` (internals/specs/tour-deploy.md, a site for a static host) the reference and the sources are
---written once, in the default language, their interface texts keyed for the browser to translate
---(`_luna/i18n.js` and `_luna/i18n/<lang>.js`); a translation holds only the guides, and the search index
---is shared (each language's guides in `_luna/search/guides-<lang>.js`). It writes `netlify.toml` and
---`_headers`.
---
---The site is built once per language its guides are translated into
---(`name.es.md` beside `name.md`; internals/specs/luna-doc.md, decision 39): the
---`language` (English by default) at the root, each other under `<lang>/`.
---A translation without its original is no site: nil, a message and E0714.
---@param m table
---@param opts table
---@return {files: table<string, string>, copies: table<string, string>}? site
---@return string? message
---@return string? code
function site.build(m, opts)
  -- (the names that differ only in case are found first: `file_of` spells their pages apart)
  local seen = {}
  folded = {}
  for _, list in ipairs({ m.modules or {}, m.types or {} }) do
    for _, item in ipairs(list) do
      local base = item.name:gsub("^@", ""):gsub("[^%w%._-]", "_")
      local key = base:lower()
      if seen[key] and seen[key] ~= base then folded[key] = true end
      seen[key] = seen[key] or base
    end
  end
  local default = opts.language or "en"
  local scan = guide_files.scan(opts.guides, default)
  local message, code = guide_files.problem(scan, default, opts.guides)
  if message then return nil, message, code end
  -- The README's translations (README.es.md beside README.md) translate
  -- the home page when the README is the home.
  local readmes, extra = {}, {}
  for _, lang in ipairs(guide_files.LANGUAGES) do
    local file = opts.readme and lang ~= default and opts.readme:gsub("%.md$", "." .. lang .. ".md")
    if file and fs.is_file(file) then
      readmes[lang] = file
      extra[#extra + 1] = lang
    end
  end
  local languages = guide_files.languages(scan, default, extra)
  local calls = opts.root and require("luna.cmd.doc.uses").calls(m, opts.root, opts.examples or { "examples", "tests" })
    or {}
  local built = { files = {}, copies = {} }
  -- A deploy site is a shared one (internals/specs/tour-deploy.md).
  if opts.deploy then opts.share = true end
  local root_files = {}
  local guide_of, translated = {}, {}
  for original, page in pairs(scan.pages) do guide_of[page] = original end
  for _, lang in ipairs(languages) do translated[lang] = scan.translations[lang] or {} end
  for _, lang in ipairs(languages) do
    local one = build_language(m, opts, {
      lang = lang,
      default = default,
      languages = languages,
      scan = scan,
      calls = calls,
      readmes = readmes,
      root_files = root_files,
      guide_files = guide_of,
      translated = translated,
    })
    local prefix = lang == default and "" or lang .. "/"
    for path, text in pairs(one.files) do built.files[prefix .. path] = text end
    if lang == default then built.copies = one.copies end
  end
  if opts.deploy then
    for path, text in pairs(root_files) do built.files[path] = text end
    deploy_files(built, opts)
  end
  return built
end

---The pages of modules and types only (`site.build`'s files).
---@param m table
---@param opts table
---@return table<string, string>
function site.pages(m, opts)
  local out = {}
  for name, text in pairs(site.build(m, opts).files) do
    if name:match("%.html$") and not name:find("/", 1, true) and name ~= "index.html"
      and name ~= "all.html" and name ~= "search.html"
      and not name:match("^guide%.") then
      out[name] = text
    end
  end
  return out
end

return site
