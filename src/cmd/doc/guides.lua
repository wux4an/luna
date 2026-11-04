-- luna doc's guides and their translations (internals/specs/luna-doc.md, decision
-- 39): `docs/start/hello.es.md` is the Spanish translation of
-- `docs/start/hello.md`. A file `<name>.<lang>.md` is a translation when
-- `<lang>` is one of luna's interface languages; any other `x.y.md`
-- (`v1.2.md`) is an ordinary guide. The site, `luna test` and
-- `luna doc --check` share this one reading of a guides directory.
local fs = require("@std.fs")
local t = require("luna.cmd.lib.i18n")

local guides = {}

---The languages of luna's interface, the ones a guide can be translated into.
---@type string[]
guides.LANGUAGES = { "en", "es", "pt", "fr", "it", "ro", "ca" }

---The name of each language in that language, as a switcher shows it.
---@type table<string, string>
guides.NAMES = {
  en = "English",
  es = "Español",
  pt = "Português",
  fr = "Français",
  it = "Italiano",
  ro = "Română",
  ca = "Català",
}

---`hello.es.md` is the translation of `hello.md` into `es`: the original's
---path and the language. Any other file (`v1.2.md`, `hello.md`) comes back
---as it is, without a language.
---@param rel string
---@return string original
---@return string? language
function guides.split(rel)
  local base, lang = rel:match("^(.*)%.(%l%l)%.md$")
  if base and base ~= "" and not base:match("/$") and guides.NAMES[lang] then return base .. ".md", lang end
  return rel, nil
end

---The title and order of a Markdown file's front matter, and its body.
---@param text string
---@param rel string
---@return string title
---@return number order
---@return string body
local function read_meta(text, rel)
  local meta, body = require("@std.markdown").frontmatter(text)
  meta = type(meta) == "table" and meta or {}
  local title = type(meta.title) == "string" and meta.title or body:match("^#%s+([^\n]+)") or (rel:gsub("%.md$", ""))
  return title, type(meta.order) == "number" and meta.order or math.huge, body
end

-- Guides in the order the sidebar shows them.
local function sort(list)
  table.sort(list, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    if a.title ~= b.title then return a.title < b.title end
    return a.file < b.file
  end)
end

---A guides directory: its originals, its translations and the translations
---that translate nothing. `default` is the language the originals are
---written in (`[doc] language`).
---
---- `originals`: the paths (`start/hello.md`, `index.md` too), sorted;
---- `translations`: `{[language] = {[original] = path}}`;
---- `languages`: those with a translation, the default first, in `LANGUAGES` order;
---- `orphans`: `{file, original, reason}` (`reason` is `missing` or `default`);
---- `pages`: each original's page (`guide.start.hello.html`), the same in every language.
---@param dir? string absolute
---@param default? string
---@return {originals: string[], translations: table<string, table<string, string>>, languages: string[], orphans: {file: string, original: string, reason: string}[], pages: table<string, string>}
function guides.scan(dir, default)
  default = default or "en"
  local files, set = {}, {}
  if dir and fs.is_dir(dir) then
    for entry in fs.walk(dir, { hidden = false }) do
      if entry.type == "file" and entry.name:match("%.md$") then
        local rel = entry.path:sub(#dir + 2)
        files[#files + 1] = rel
        set[rel] = true
      end
    end
  end
  table.sort(files)
  local scan = { originals = {}, translations = {}, orphans = {}, pages = {} }
  for _, rel in ipairs(files) do
    local original, lang = guides.split(rel)
    if not lang then
      scan.originals[#scan.originals + 1] = rel
    elseif not set[original] then
      scan.orphans[#scan.orphans + 1] = { file = rel, original = original, reason = "missing" }
    elseif lang == default then
      scan.orphans[#scan.orphans + 1] = { file = rel, original = original, reason = "default" }
    else
      scan.translations[lang] = scan.translations[lang] or {}
      scan.translations[lang][original] = rel
    end
  end
  -- A page per original, named after it, in the order the originals are
  -- shown: `docs/a/b.md` and `docs/a.b.md` would share a page, the second
  -- gets -2 (the same in every language).
  local list = {}
  for _, rel in ipairs(scan.originals) do
    local title, order = read_meta(fs.read(dir .. "/" .. rel) or "", rel)
    list[#list + 1] = {
      file = rel,
      title = title,
      order = order,
      page = "guide." .. rel:gsub("%.md$", ""):gsub("/", "."):gsub("[^%w%._-]", "_") .. ".html",
    }
  end
  sort(list)
  local taken = {}
  for _, g in ipairs(list) do
    local page, n = g.page, 1
    while taken[page] do
      n = n + 1
      page = g.page:gsub("%.html$", "-" .. n .. ".html")
    end
    taken[page], scan.pages[g.file] = true, page
  end
  scan.languages = guides.languages(scan, default, {})
  return scan
end

---The languages of a site: `default` first, then the others that have a
---translation (in `scan`, or in `extra`, a list), in `LANGUAGES` order.
---@param scan table
---@param default string
---@param extra string[]
---@return string[]
function guides.languages(scan, default, extra)
  local present = {}
  for lang in pairs(scan.translations) do present[lang] = true end
  for _, lang in ipairs(extra) do present[lang] = true end
  local out = { default }
  for _, lang in ipairs(guides.LANGUAGES) do
    if lang ~= default and present[lang] then out[#out + 1] = lang end
  end
  return out
end

---The error for the orphans of a scan: one line per file (shown as luna
---shows paths, from the current directory), and its code (E0714); nil
---when there are none.
---@param scan table
---@param default string
---@param dir? string the guides' directory, absolute
---@return string? message
---@return string? code
function guides.problem(scan, default, dir)
  if #scan.orphans == 0 then return nil end
  local from_cwd = require("luna.cmd.lib.paths").from_cwd
  local function shown(rel)
    return dir and from_cwd(dir .. "/" .. rel) or rel
  end
  local lines = {}
  for i, orphan in ipairs(scan.orphans) do
    if orphan.reason == "default" then
      lines[i] = t("{file}: written in the site's language ({language}); the original is {original}", {
        file = shown(orphan.file), language = default, original = shown(orphan.original) })
    else
      lines[i] = t("{file}: a translation without its original ({original} does not exist)", {
        file = shown(orphan.file), original = shown(orphan.original) })
    end
  end
  return table.concat(lines, "\n"), "E0714"
end

---Checks a guides directory: true, or nil, a message and E0714 when a
---translation has no original.
---@param dir? string
---@param default? string
---@return boolean? ok
---@return string? message
---@return string? code
function guides.check(dir, default)
  default = default or "en"
  local message, code = guides.problem(guides.scan(dir, default), default, dir)
  if message then return nil, message, code end
  return true
end

---The guides of a site in `lang`: the translation where there is one, else
---the original (`untranslated`, when `lang` is not the default). Each is
---`{file, title, order, page, body, untranslated?}`: `file` is the
---original's path (what links between guides name), `page` its page.
---`index.md` (the home) is not a guide.
---@param scan table
---@param dir? string
---@param lang string
---@param default string
---@return table[]
function guides.list(scan, dir, lang, default)
  local list = {}
  for _, rel in ipairs(scan.originals) do
    if rel ~= "index.md" then
      local translated = lang ~= default and scan.translations[lang] and scan.translations[lang][rel]
      local title, order, body = read_meta(fs.read(dir .. "/" .. (translated or rel)) or "", rel)
      list[#list + 1] = {
        file = rel,
        title = title,
        order = order,
        page = scan.pages[rel],
        body = body,
        untranslated = lang ~= default and not translated or nil,
      }
    end
  end
  sort(list)
  return list
end

return guides
