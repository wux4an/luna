-- The tour's deploy profile (internals/specs/tour-deploy.md): `luna run scripts/tour.lua <dir> --deploy`, a
-- site for a static host with the reference written once. The tree is built once (a few seconds with
-- a warm model, minutes without) and read by every test.
local env = require("@std.env")
local fs = require("@std.fs")
local json = require("@std.json")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local LANGS = { "en", "es", "pt", "fr", "it", "ro", "ca" }

-- The size of the deployed tree when this profile was measured (bytes; the plain site then was
-- 133263690 bytes, 4785 files). A test fails when the tree grows past it by more than 10 %.
local RECORDED = 42947779

local built
local function site()
  if built then return built end
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  local r = assert(process.run({ LUNA, "run", "scripts/tour.lua", dir .. "/site", "--deploy" }, {
    clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 900,
  }))
  test.eq(r.code, 0, r.stderr)
  local files, size = {}, 0
  for entry in fs.walk(dir .. "/site") do
    if entry.type == "file" then
      local text = assert(fs.read(entry.path))
      files[entry.path:sub(#dir + 7)] = text
      size = size + #text
    end
  end
  fs.remove(dir, { recursive = true })
  built = { files = files, size = size }
  return built
end

-- The catalog of a language, decoded (`lunaI18n["es"] = {…};`).
local function catalog(files, code)
  local text = assert(files["_luna/i18n/" .. code .. ".js"], code)
  local body = assert(text:match("lunaI18n%[%b\"\"%] = (.*);\n$"), code)
  return assert(json.decode(body))
end

-- Every relative link and source of the HTML pages resolves to a file, and its anchor to an id.
local function check_links(files)
  local ids = {}
  for name, text in pairs(files) do
    if name:match("%.html$") then
      ids[name] = {}
      for id in text:gmatch('id="([^"]+)"') do ids[name][id] = true end
    end
  end
  local checked = 0
  for name, text in pairs(files) do
    if name:match("%.html$") then
      local base = name:match("^(.*)/[^/]*$") or ""
      for attr, link in text:gmatch('(%a+)="([^"]*)"') do
        if attr == "href" or attr == "src" then
          test.ok(not link:match("^/") and not link:match("^file:"), name .. ": absolute " .. link)
          if not link:match("^%a[%w+.-]*:") and link ~= "" then
            local page, anchor = link:match("^([^#?]*)[?]?[^#]*#?(.*)$")
            local target = page == "" and name or (base == "" and page or base .. "/" .. page)
            local parts = {}
            for part in target:gmatch("[^/]+") do
              if part == ".." then parts[#parts] = nil elseif part ~= "." then parts[#parts + 1] = part end
            end
            target = table.concat(parts, "/")
            test.ok(files[target], name .. ": " .. link)
            if anchor ~= "" and ids[target] then test.ok(ids[target][anchor], name .. ": " .. link) end
            checked = checked + 1
          end
        end
      end
    end
  end
  return checked
end

test("the reference and the sources are written once; a translation holds only its guides and home", function()
  local files = site().files
  test.ok(files["std.fs.html"] and files["source/fs/fs.lua.html"] and files["all.html"] and files["search.html"])
  test.ok(files["llms.txt"] and files["llms-full.txt"] and files["std.fs.md"], "the root's Markdown")
  for _, code in ipairs(LANGS) do
    if code ~= "en" then
      test.ok(files[code .. "/index.html"] and files[code .. "/guide.start.hello.html"], code)
      test.eq(files[code .. "/std.fs.html"], nil, code)
      test.eq(files[code .. "/all.html"], nil, code)
      test.eq(files[code .. "/search.html"], nil, code)
      test.eq(files[code .. "/llms.txt"], nil, code)
      for name in pairs(files) do
        test.ok(not name:match("^" .. code .. "/source/") and not name:match("^" .. code .. "/std%."), name)
        test.ok(not name:match("^" .. code .. "/_luna/"), name)
      end
    end
    test.ok(files["_luna/i18n/" .. code .. ".js"], "a catalog for " .. code)
    test.ok(files["_luna/search/guides-" .. code .. ".js"], "the guides' search for " .. code)
  end
  test.ok(files["_luna/i18n.js"] and files["_luna/site.js"] and files["_luna/site.css"])
  -- The assets and the index are written once.
  test.ok(files["_luna/search/index.js"] and files["_luna/links.js"])
end)

test("every relative link resolves, in the root and in each translation", function()
  local checked = check_links(site().files)
  test.ok(checked > 10000, "links checked: " .. checked)
end)

test("the pages are complete without JavaScript, in English; a translation in its own language", function()
  local files = site().files
  local page = files["std.fs.html"]
  for _, text in ipairs({ "Parameter", "Returns", "Functions", "Modules", "Contents of this page", "Skip to the content" }) do
    test.ok(page:find(text, 1, true), text)
  end
  test.ok(page:find('id="@std.fs.read"', 1, true), "the content is in the page")
  test.ok(files["search.html"]:find("<noscript>", 1, true), "the search says what it needs")
  test.ok(files["source/fs/fs.lua.html"]:find('id="L14"', 1, true), "a source line has its anchor")
  -- A translation is written in its language, with nothing to translate in the browser.
  local es = files["es/guide.start.hello.html"]
  test.ok(es:find('<html lang="es"', 1, true) and es:find("Ir al contenido", 1, true))
  test.ok(not es:find("data-i18n", 1, true), "a translation has no keys")
  test.ok(files["es/index.html"]:find("Módulos", 1, true))
  -- The reference's links from a translation go to the root's pages.
  test.ok(files["es/index.html"]:find('href="../std.fs.html"', 1, true))
  test.ok(es:find('action="../search.html"', 1, true) and es:find('href="../all.html"', 1, true))
end)

test("the keys of the interface resolve in all the catalogs", function()
  local files = site().files
  local used, count = {}, 0
  for name, text in pairs(files) do
    if name:match("%.html$") and not name:match("^%a%a/") then
      for key in text:gmatch('data%-i18n="([^"]+)"') do used[key] = name end
      for spec in text:gmatch('data%-i18n%-attr="([^"]+)"') do
        for key in spec:gmatch("=([%w_]+)") do used[key] = name end
      end
    end
  end
  local catalogs = {}
  for _, code in ipairs(LANGS) do catalogs[code] = catalog(files, code) end
  for key, name in pairs(used) do
    count = count + 1
    for _, code in ipairs(LANGS) do test.ok(catalogs[code][key] ~= nil, code .. ": " .. key .. " (" .. name .. ")") end
  end
  test.ok(count > 40, "keys in use: " .. count)
  -- A translation really translates: the catalogs differ from English where it is not a name.
  test.eq(catalogs.es.skip, "Ir al contenido")
  test.ok(catalogs.fr.parameter ~= catalogs.en.parameter)
  test.eq(catalogs.en.skip, "Skip to the content")
  -- The guides: a title for every page that is translated, and the home.
  for _, code in ipairs(LANGS) do
    local titles = 0
    for key in pairs(catalogs[code]) do
      local page = key:match("^g%.(guide%..+)$")
      if page then
        titles = titles + 1
        test.ok(files[(code == "en" and "" or code .. "/") .. page], code .. ": " .. page)
      end
    end
    test.ok(titles > 50, code .. ": guide titles " .. titles)
    test.ok(catalogs[code]["g.index.html"], code)
  end
  -- A placeholder of a template is the same in every language.
  for _, key in ipairs({ "since", "see_also", "extends", "errors_codes", "docs_from", "lua_versions" }) do
    local want = {}
    for name in catalogs.en[key]:gmatch("{(%w+)}") do want[#want + 1] = name end
    for _, code in ipairs(LANGS) do
      for _, name in ipairs(want) do test.ok(catalogs[code][key]:find("{" .. name .. "}", 1, true), code .. ": " .. key) end
    end
  end
end)

test("the switcher: a reference page stays and changes the language; a guide goes to its translation", function()
  local files = site().files
  -- A reference page: every language is a link with its code, the list marked to stay.
  local ref = files["std.fs.html"]
  test.ok(ref:find('<details class="langs" data-stay>', 1, true))
  for _, code in ipairs(LANGS) do test.ok(ref:find('data-lang="' .. code .. '"', 1, true), code) end
  test.ok(ref:find('href="std.fs.html" lang="en"', 1, true), "English stays on the page")
  test.ok(files["source/fs/fs.lua.html"]:find("data-stay", 1, true), "a source too")
  -- A guide: the same page in each language, none marked to stay.
  local guide = files["guide.start.hello.html"]
  test.ok(not guide:find("data-stay", 1, true))
  test.ok(guide:find('href="es/guide.start.hello.html" lang="es"', 1, true), "the translation")
  local es = files["es/guide.start.hello.html"]
  test.ok(es:find('href="../guide.start.hello.html" lang="en"', 1, true), "back to English")
  test.ok(es:find('href="../fr/guide.start.hello.html" lang="fr"', 1, true), "to another language")
  -- The script keeps the choice, else the browser's languages, else English.
  local script = files["_luna/i18n.js"]
  test.ok(script:find("localStorage", 1, true) and script:find("navigator.languages", 1, true))
  test.ok(script:find('return "en"', 1, true))
  -- The script runs in the head, before the switcher's list exists: the language is read once the
  -- document is parsed, never at load (a browser run found it always English).
  local at = assert(script:find('addEventListener("DOMContentLoaded"', 1, true))
  -- A language read at load also marks the switcher (it said English while the interface was Spanish).
  test.ok(script:find("mark(list, chosen)", at, true), "the switcher shows the language chosen at load")
  local from = 1
  while true do
    local found = script:find("preferred()", from, true)
    if not found then break end
    test.ok(found > at or script:sub(found - 9, found - 1) == "function ", "preferred() is called at load")
    from = found + 1
  end
end)

test("the search: names once at the root, each language's guides in a file of their own", function()
  local files = site().files
  local index = files["_luna/search/index.js"]
  test.ok(index:find('"n":"@std.fs.read"', 1, true))
  test.ok(not index:find('"k":"guide"', 1, true), "no guide in the shared index")
  local es = files["_luna/search/guides-es.js"]
  test.ok(es:find('lunaSearch.guides["es"]', 1, true) and es:find('"h":"es/guide.', 1, true))
  test.ok(files["_luna/search/guides-en.js"]:find('"h":"guide.', 1, true))
end)

test("netlify.toml and _headers: long cache for _luna/, the types of .md and llms*.txt, no redirects", function()
  local files = site().files
  for _, name in ipairs({ "netlify.toml", "_headers" }) do
    local text = assert(files[name], name)
    test.ok(text:find("_luna/*", 1, true) and text:find("max-age=31536000", 1, true), name)
    test.ok(text:find("text/markdown", 1, true) and text:find("llms.txt", 1, true), name)
    test.ok(text:find("llms-full.txt", 1, true), name)
    test.ok(not text:find("redirect", 1, true), name)
  end
  -- The assets are addressed by a version, so a long cache is safe.
  test.ok(files["std.fs.html"]:find("_luna/site.css?v=", 1, true) and not files["std.fs.html"]:find("LUNAV", 1, true))
  test.ok(files["es/index.html"]:find("../_luna/i18n.js?v=", 1, true), "a translation keeps the reader's choice")
end)

test("the fonts are versioned by their contents, so the long cache is safe for them too", function()
  local files = site().files
  local css = files["_luna/site.css"]
  local count = 0
  for url in css:gmatch("url%((fonts/[^)]*)%)") do
    count = count + 1
    test.ok(url:match("%.woff2%?v=%x+$"), "an unversioned font: " .. url)
  end
  test.ok(count > 0, "the stylesheet names fonts")
  -- the page's version covers the stylesheet, which carries the fonts'
  test.ok(files["std.fs.html"]:find("_luna/site.css?v=", 1, true))
end)

test("the browser scripts read catalogs by own properties, and the search is refreshed by a language switch", function()
  local files = site().files
  local script = files["_luna/i18n.js"]
  test.ok(script:find("hasOwnProperty", 1, true), "own-property lookups")
  test.ok(not script:find("cat%[") and not script:find("lunaI18n%[code%]"), "no direct lookup of a catalog")
  local search = files["_luna/site.js"]
  test.ok(search:find('addEventListener("luna-i18n"', 1, true), "the search follows the language")
  test.ok(search:find("hasOwnProperty", 1, true))
end)

test("size: the deployed tree stays within 10 % of what was measured", function()
  local size = site().size
  test.ok(size <= RECORDED * 1.10, ("the deployed tree is %d bytes; recorded %d (+10 %% is %d)"):format(
    size, RECORDED, math.floor(RECORDED * 1.10)))
  -- And well under a third of the plain site (133263690 bytes).
  test.ok(size < 133263690 / 3, "under a third of the plain size: " .. size)
end)
