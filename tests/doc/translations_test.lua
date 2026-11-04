-- luna doc's translated guides (internals/specs/luna-doc.md, decision 39):
-- `hello.es.md` is the Spanish `hello.md`, found with nothing configured.
-- The fixture (fixtures/translated) has a guide with two translations, an
-- untranslated guide, `v1.2.md` (no translation) and a home in Spanish.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local guides = require("luna.cmd.doc.guides")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local FIXTURE = "tests/doc/fixtures/translated"

local function luna(cwd, ...)
  return assert(process.run({ LUNA, ... }, {
    cwd = cwd, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

-- Every file of a directory, by its path inside it.
local function tree(dir)
  local out = {}
  for entry in fs.walk(dir) do
    if entry.type == "file" then out[entry.path:sub(#dir + 2)] = assert(fs.read(entry.path)) end
  end
  return out
end

-- A temporary directory, removed after `fn(dir)`.
local function with_dir(fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

-- A copy of the fixture in a temporary directory, with `changes` over it
-- (`{[path] = text}`, false removes a file), given to `fn(dir)`.
local function with_copy(changes, fn)
  with_dir(function(dir)
    for path, text in pairs(tree(FIXTURE)) do assert(fs.write(dir .. "/" .. path, text, { parents = true })) end
    for path, text in pairs(changes) do
      if text == false then
        assert(fs.remove(dir .. "/" .. path))
      else
        assert(fs.write(dir .. "/" .. path, text, { parents = true }))
      end
    end
    fn(dir)
  end)
end

-- The fixture's site, built once.
local built
local function site()
  if not built then
    with_dir(function(dir)
      local r = luna(FIXTURE, "doc", "-o", dir)
      test.eq(r.code, 0, r.stderr)
      built = tree(dir)
    end)
  end
  return built
end

test("a file name is a translation only when its last part is a language of luna", function()
  test.eq({ guides.split("hello.es.md") }, { "hello.md", "es" })
  test.eq({ guides.split("start/hello.fr.md") }, { "start/hello.md", "fr" })
  test.eq({ guides.split("index.ca.md") }, { "index.md", "ca" })
  test.eq({ guides.split("v1.2.md") }, { "v1.2.md" })
  test.eq({ guides.split("hello.md") }, { "hello.md" })
  test.eq({ guides.split("notes.zz.md") }, { "notes.zz.md" })
  test.eq({ guides.split("a.b.c.md") }, { "a.b.c.md" })
  test.eq({ guides.split(".es.md") }, { ".es.md" })
  test.eq({ guides.split("dir/.es.md") }, { "dir/.es.md" })
  test.eq({ guides.split("README.es.md") }, { "README.md", "es" })
end)

test("the site is built once per language present: the default at the root, the others under <lang>/", function()
  local files = site()
  for _, name in ipairs({ "index.html", "guide.start.hello.html", "greet.html", "all.html", "search.html",
    "llms.txt", "llms-full.txt", "guide.start.hello.md", "greet.md", "_luna/search/index.js", "_luna/links.js",
    "source/src/greet.lua.html" }) do
    test.ok(files[name], name)
    for _, lang in ipairs({ "es", "fr" }) do test.ok(files[lang .. "/" .. name], lang .. "/" .. name) end
  end
  -- Nothing for a language nobody translated, nor for `v1.2.md`'s "2".
  for name in pairs(files) do
    test.ok(not name:match("^en/") and not name:match("^pt/") and not name:match("^2/"), name)
  end
  -- The assets are written once.
  test.ok(files["_luna/site.css"] and files["_luna/site.js"] and files["_luna/manifest.txt"])
  test.ok(not files["es/_luna/site.css"] and not files["fr/_luna/site.js"], "assets are shared")
end)

test("a guide is its translation where there is one, the original where there is not, with a note", function()
  local files = site()
  local root, es, fr = files["guide.start.hello.html"], files["es/guide.start.hello.html"],
    files["fr/guide.start.hello.html"]
  test.ok(root:find("<h1 id=\"hello\">Hello</h1>", 1, true) and root:find("<html lang=\"en\"", 1, true), root)
  test.ok(es:find("<h1 id=\"hola\">Hola</h1>", 1, true) and es:find("<html lang=\"es\"", 1, true), "Spanish")
  test.ok(fr:find("<h1 id=\"bonjour\">Bonjour</h1>", 1, true), "French")
  test.ok(not es:find("untranslated", 1, true) and not root:find("untranslated", 1, true), "no note on a translation")
  -- `next` is translated into nothing: the original, with the note in each language.
  local next_es, next_fr = files["es/guide.start.next.html"], files["fr/guide.start.next.html"]
  test.ok(next_es:find("<h1 id=\"next\">Next</h1>", 1, true), "the original")
  test.ok(next_es:find('<p class="notice untranslated" lang="es">Esta página aún no está traducida.</p>', 1, true),
    next_es)
  test.ok(next_fr:find("Cette page n&#39;est pas encore traduite.", 1, true), next_fr)
  test.ok(next_es:find('<div class="doc" lang="en">', 1, true), "the original's text says its language")
  test.ok(not files["guide.start.next.html"]:find("untranslated", 1, true), "the original needs no note")
  -- The code of a translation is its own.
  test.ok(es:find("Mundo", 1, true) and not root:find("Mundo", 1, true))
end)

test("v1.2.md is an ordinary guide, in every language", function()
  local files = site()
  test.ok(files["guide.v1.2.html"]:find("What changed in 1.2.", 1, true))
  test.ok(files["es/guide.v1.2.html"]:find("What changed in 1.2.", 1, true))
  test.ok(files["es/guide.v1.2.html"]:find("untranslated", 1, true), "untranslated in Spanish")
  test.ok(files["llms.txt"]:find("[Release 1.2](guide.v1.2.md)", 1, true), files["llms.txt"])
end)

test("titles and order come from each file's own front matter", function()
  local files = site()
  local function order(page)
    local nav = page:match('<nav class="side".-</nav>')
    local hello = nav:find(">Hello<", 1, true) or nav:find(">Hola<", 1, true) or nav:find(">Bonjour<", 1, true)
    local next_ = nav:find(">Next<", 1, true)
    return hello, next_
  end
  -- English: Hello (2) < Next (3); Spanish: Hola (1) < Next (3); French: Bonjour has no order, so Next first.
  local hello, next_ = order(files["index.html"])
  test.ok(hello < next_, "English")
  hello, next_ = order(files["es/index.html"])
  test.ok(hello < next_, "Spanish")
  hello, next_ = order(files["fr/index.html"])
  test.ok(next_ < hello, "French")
  test.ok(files["es/index.html"]:find(">Políglota</h1>", 1, true), "the home is index.es.md")
  test.ok(files["index.html"]:find("<h1 id=\"polyglot\">Polyglot</h1>", 1, true))
  -- French has no home of its own: the original, with the note.
  test.ok(files["fr/index.html"]:find("<h1 id=\"polyglot\">Polyglot</h1>", 1, true))
  test.ok(files["fr/index.html"]:find('class="notice untranslated"', 1, true))
  test.ok(not files["es/index.html"]:find("untranslated", 1, true))
end)

test("the reference pages are the same content with the language's interface", function()
  local files = site()
  local en, es = files["greet.html"], files["es/greet.html"]
  test.ok(en:find("Greets someone by name.", 1, true) and es:find("Greets someone by name.", 1, true), "the docs")
  test.ok(en:find('id="greet.hello"', 1, true) and es:find('id="greet.hello"', 1, true), "the item")
  test.ok(en:find(">Functions<", 1, true) and es:find(">Funciones<", 1, true), "the interface's words")
  test.ok(es:find('<a href="source/src/greet.lua.html#L', 1, true), "the source link stays inside the language")
  -- The same docs, the same module: only the interface differs.
  test.eq(files["greet.md"], files["es/greet.md"])
  -- The guide that mentions the item is that language's.
  test.ok(es:find('<a href="guide.start.hello.html">Hola</a>', 1, true), "mentioned in the Spanish guide")
  test.ok(en:find('<a href="guide.start.hello.html">Hello</a>', 1, true), "mentioned in the English guide")
end)

test("the switcher links the same page in each language, only when there is more than one", function()
  local files = site()
  local function switcher(name)
    local list = files[name]:match('<details class="langs">(.-)</details>')
    test.ok(list, name .. ": a switcher")
    return list
  end
  local en = switcher("guide.start.hello.html")
  test.ok(en:find('href="guide.start.hello.html" lang="en" hreflang="en" aria-current="true">English<', 1, true), en)
  test.ok(en:find('href="es/guide.start.hello.html" lang="es" hreflang="es">Español<', 1, true), en)
  test.ok(en:find('href="fr/guide.start.hello.html" lang="fr" hreflang="fr">Français<', 1, true), en)
  local es = switcher("es/guide.start.hello.html")
  test.ok(es:find('href="../guide.start.hello.html" lang="en"', 1, true), es)
  test.ok(es:find('href="../es/guide.start.hello.html" lang="es" hreflang="es" aria-current="true"', 1, true), es)
  test.ok(es:find('href="../fr/guide.start.hello.html"', 1, true), es)
  -- A page below the language's directory (a source page) goes up as far.
  local source = switcher("es/source/src/greet.lua.html")
  test.ok(source:find('href="../../../source/src/greet.lua.html" lang="en"', 1, true), source)
  test.ok(source:find('href="../../../fr/source/src/greet.lua.html" lang="fr"', 1, true), source)
  -- No choice, no menu: a project nobody translated has none.
  with_dir(function(dir)
    local r = luna("tests/doc/fixtures/project", "doc", "-o", dir)
    test.eq(r.code, 0, r.stderr)
    local plain = tree(dir)
    test.ok(not plain["index.html"]:find("langs", 1, true) and not plain["greet.html"]:find("hreflang", 1, true))
    test.ok(not plain["greet.html"]:find("data-lang", 1, true))
    for name in pairs(plain) do test.ok(not name:match("^%a%a/"), name) end
  end)
end)

test("every link resolves inside the site, in every language, and nothing is absolute", function()
  local files = site()
  local ids = {}
  for name, text in pairs(files) do
    if name:match("%.html$") then
      ids[name] = {}
      for id in text:gmatch('id="([^"]+)"') do ids[name][id] = true end
    end
  end
  local count = 0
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
            count = count + 1
          end
        end
      end
    end
  end
  test.ok(count > 200, "links were checked: " .. count)
end)

test(".md links between guides stay in the language, translated or not", function()
  local files = site()
  -- hello -> next: the page of the same language (`next` is the original everywhere).
  test.ok(files["es/guide.start.hello.html"]:find('<a href="guide.start.next.html">la guía siguiente</a>', 1, true))
  test.ok(files["fr/guide.start.hello.html"]:find('<a href="guide.start.next.html">la suite</a>', 1, true))
  test.ok(files["es/guide.start.next.html"]:find('<a href="guide.start.hello.html">back</a>', 1, true))
  test.ok(files["es/index.html"]:find('<a href="guide.start.hello.html">Hola</a>', 1, true))
  -- The same in the Markdown copies.
  test.ok(files["es/guide.start.hello.md"]:find("](guide.start.next.md)", 1, true))
  test.ok(files["es/guide.start.next.md"]:find("](guide.start.hello.md)", 1, true))
  test.ok(files["es/guide.start.hello.md"]:find("Mundo", 1, true) and
    not files["guide.start.hello.md"]:find("Mundo", 1, true))
  -- A link by the translation's own name goes to the same page.
  with_copy({ ["docs/start/next.md"] = "# Next\n\nGo [back](hello.es.md).\n" }, function(dir)
    local out = dir .. "/site"
    local r = luna(dir, "doc", "-o", out)
    test.eq(r.code, 0, r.stderr)
    local es = assert(fs.read(out .. "/es/guide.start.next.html"))
    test.ok(es:find('<a href="guide.start.hello.html">back</a>', 1, true), es)
  end)
end)

test("each language has its own search index, A-Z, llms.txt and Markdown copies", function()
  local files = site()
  test.ok(files["_luna/search/index.js"]:find('"n":"Hello"', 1, true) and
    not files["_luna/search/index.js"]:find("Hola", 1, true))
  test.ok(files["es/_luna/search/index.js"]:find('"n":"Hola"', 1, true) and
    not files["es/_luna/search/index.js"]:find('"n":"Hello"', 1, true))
  test.ok(files["es/_luna/search/index.js"]:find('"function":"función"', 1, true), "the kinds in Spanish")
  test.ok(files["_luna/search/index.js"]:find('"function":"function"', 1, true))
  test.ok(files["es/_luna/search/index.js"]:find('"h":"guide.start.hello.html#hola"', 1, true),
    "links are the language's own")
  test.ok(files["es/all.html"]:find("Cada nombre documentado", 1, true) or files["es/all.html"]:find("Índice", 1, true))
  test.ok(files["llms.txt"]:find("- [Hello](guide.start.hello.md)", 1, true))
  test.ok(files["es/llms.txt"]:find("- [Hola](guide.start.hello.md)", 1, true), files["es/llms.txt"])
  test.ok(files["fr/llms.txt"]:find("- [Bonjour](guide.start.hello.md)", 1, true))
  test.ok(files["es/llms-full.txt"]:find("Llama a", 1, true) and not files["llms-full.txt"]:find("Llama a", 1, true))
  test.ok(files["_luna/links.js"] and files["es/_luna/links.js"])
end)

test("assets are reached from the language's directory; the script knows its language", function()
  local files = site()
  local es = files["es/guide.start.hello.html"]
  test.ok(es:find('<link rel="stylesheet" href="../_luna/site.css">', 1, true), es)
  test.ok(es:find('<script src="../_luna/site.js" data-lang="es"></script>', 1, true), es)
  local root = files["guide.start.hello.html"]
  test.ok(root:find('<script src="_luna/site.js"></script>', 1, true), root)
  -- A source page: down into the language, then up to the root.
  test.ok(files["es/source/src/greet.lua.html"]:find('href="../../../_luna/site.css"', 1, true))
  test.ok(files["_luna/site.js"]:find('getAttribute("data-lang")', 1, true))
end)

test("a relative [doc] std_url is reached from <lang>/ by going up", function()
  local guide = "# Names\n\nSee [`fs.read`].\n"
  with_dir(function(dir)
    assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n\n[doc]\nstd_url = "std"\n'))
    assert(fs.write(dir .. "/src/m.lua", "local m = {}\nreturn m\n", { parents = true }))
    assert(fs.write(dir .. "/docs/names.md", guide, { parents = true }))
    assert(fs.write(dir .. "/docs/names.es.md", guide, { parents = true }))
    local r = luna(dir, "doc", "-o", dir .. "/site")
    test.eq(r.code, 0, r.stderr)
    local en, es = fs.read(dir .. "/site/guide.names.html"), fs.read(dir .. "/site/es/guide.names.html")
    test.ok(en:find('href="std/std.fs.html#', 1, true), en)
    test.ok(es:find('href="../std/std.fs.html#', 1, true), es)
  end)
end)

test("the default language is [doc] language: originals in it, the others under <lang>/", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n\n[doc]\nlanguage = "es"\n'))
    assert(fs.write(dir .. "/src/m.lua", "-- Un módulo.\nlocal m = {}\nreturn m\n", { parents = true }))
    assert(fs.write(dir .. "/docs/uno.md", "# Uno\n", { parents = true }))
    assert(fs.write(dir .. "/docs/uno.en.md", "# One\n", { parents = true }))
    local r = luna(dir, "doc", "-o", dir .. "/site")
    test.eq(r.code, 0, r.stderr)
    local root, en = fs.read(dir .. "/site/guide.uno.html"), fs.read(dir .. "/site/en/guide.uno.html")
    test.ok(root:find('<html lang="es"', 1, true) and root:find(">Uno<", 1, true), root)
    test.ok(en:find('<html lang="en"', 1, true) and en:find(">One<", 1, true), en)
    test.ok(en:find('href="../guide.uno.html" lang="es" hreflang="es"', 1, true), en)
    test.ok(fs.is_file(dir .. "/site/en/m.html") and not fs.exists(dir .. "/site/es"))
  end)
end)

test("a README is the home, and README.es.md its translation", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n'))
    assert(fs.write(dir .. "/src/m.lua", "local m = {}\nreturn m\n", { parents = true }))
    assert(fs.write(dir .. "/README.md", "# Readme\n"))
    assert(fs.write(dir .. "/README.es.md", "# Léame\n"))
    local r = luna(dir, "doc", "-o", dir .. "/site")
    test.eq(r.code, 0, r.stderr)
    test.ok(fs.read(dir .. "/site/index.html"):find(">Readme<", 1, true))
    local es = fs.read(dir .. "/site/es/index.html")
    test.ok(es:find(">Léame<", 1, true) and not es:find("untranslated", 1, true), es)
  end)
end)

test("the same sources give the same bytes, from any directory", function()
  with_copy({}, function(copy)
    with_dir(function(a)
      with_dir(function(b)
        test.eq(luna(FIXTURE, "doc", "-o", a).code, 0)
        test.eq(luna(copy, "doc", "-o", b).code, 0)
        local x, y = tree(a), tree(b)
        local names = {}
        for name in pairs(x) do names[#names + 1] = name end
        table.sort(names)
        test.ok(#names > 60, "files: " .. #names)
        for _, name in ipairs(names) do test.ok(x[name] == y[name], name) end
        for name in pairs(y) do test.ok(x[name], name) end
      end)
    end)
  end)
end)

test("a site rebuilt after a translation is removed drops the language's files", function()
  with_copy({}, function(dir)
    local out = dir .. "/site"
    test.eq(luna(dir, "doc", "-o", out).code, 0)
    test.ok(fs.is_file(out .. "/fr/index.html"))
    assert(fs.remove(dir .. "/docs/start/hello.fr.md"))
    test.eq(luna(dir, "doc", "-o", out).code, 0)
    test.ok(not fs.exists(out .. "/fr/index.html"), "fr/ is gone")
    test.ok(fs.is_file(out .. "/es/index.html"))
  end)
end)

test("luna doc in the terminal and --format are unchanged by translations", function()
  local r = luna(FIXTURE, "doc", "greet.hello")
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("Greets someone by name.", 1, true), r.stdout)
  with_dir(function(dir)
    r = luna(FIXTURE, "doc", "--format", "md", "-o", dir)
    test.eq(r.code, 0, r.stderr)
    local files = tree(dir)
    test.ok(files["greet.md"])
    for name in pairs(files) do test.ok(not name:match("^%a%a/") and not name:match("guide"), name) end
    r = luna(FIXTURE, "doc", "--format", "json", "-o", dir)
    test.eq(r.code, 0, r.stderr)
    test.ok(tree(dir)["luna-doc.json"])
  end)
end)
