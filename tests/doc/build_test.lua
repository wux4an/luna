-- luna doc's site (internals/specs/luna-doc.md): what `luna doc` writes. Every
-- link resolves inside the site (pages, anchors, assets), nothing is
-- absolute, two builds are the same bytes, and [doc] is honoured.
local brotli = require("@std.compress.brotli")
local gzip = require("@std.compress.gzip")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

-- Windows has no symbolic links, FIFOs or POSIX modes in @std.fs (internals/specs/release-pipeline.md, phase 5b, stage 3):
-- a test that needs one is skipped there, with the reason in its name.
local function posix(name, reason, fn)
  if require("@std.env").os == "windows" then
    test.skip(name .. " (skipped on Windows: " .. reason .. ")", fn)
  else
    test(name, fn)
  end
end

package.path = "./?.lua;" .. package.path
local tour = require("scripts.lib.tour")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local PROJECT = "tests/doc/fixtures/project"

local function doc(cwd, ...)
  return assert(process.run({ LUNA, "doc", ... }, {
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

-- The tour's tree as a reader sees it: a file stored as `<path>.br` or `.gz`
-- under `<path>`, decompressed.
local function stored_tree(dir)
  local out = {}
  for path, text in pairs(tree(dir)) do
    if path:match("%.br$") then
      out[path:gsub("%.br$", "")] = assert(brotli.decompress(text, { max = false }))
    elseif path:match("%.gz$") then
      out[path:gsub("%.gz$", "")] = assert(gzip.decompress(text, { max = false }))
    else
      out[path] = text
    end
  end
  return out
end

local function with_site(fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

test("the site: home, guides in their order, modules, types, sources, index, search", function()
  with_site(function(dir)
    local r = doc(PROJECT, "-o", dir)
    test.eq(r.code, 0, r.stderr)
    local files = tree(dir)
    for _, name in ipairs({ "index.html", "all.html", "search.html", "greet.html", "User.case.html",
      "guide.intro.html", "guide.advanced.tips.html", "source/src/greet.lua.html", "_luna/site.css", "_luna/site.js",
      "_luna/fonts/LICENSE-IBM-Plex-Sans.txt", "_luna/manifest.txt", "_luna/search/index.js" }) do
      test.ok(files[name], name)
    end
    test.ok(files["index.html"]:find("Greets people in several languages", 1, true), "the README is the home")
    local intro, tips = files["index.html"]:find("Getting started", 1, true), files["index.html"]:find(">Tips<", 1, true)
    test.ok(intro and tips and intro < tips, "guides in their order")
    test.ok(files["source/src/greet.lua.html"]:find('id="L14"', 1, true))
    -- Markdown beside the pages, and the indexes for programs.
    test.ok(files["greet.md"]:find("# `greet`", 1, true), "greet.md")
    test.ok(files["guide.intro.md"]:find("Call [`greet.hello`]", 1, true), "a guide's Markdown")
    test.ok(files["greet.html"]:find('<a href="greet.md" data-copy-md>', 1, true), "copy as Markdown")
    test.ok(files["llms.txt"]:find("- [greet](greet.md): Greetings in several languages.", 1, true), files["llms.txt"])
    test.ok(files["llms.txt"]:find("- [Getting started](guide.intro.md)", 1, true), files["llms.txt"])
    test.ok(files["llms-full.txt"]:find("## `greet.hello`", 1, true), "llms-full.txt")
    -- Where greet.hello is used: a test calls it, a guide links to it.
    local greet = files["greet.html"]
    test.ok(greet:find('href="source/tests/greet_check.lua.html#L3">tests/greet_check.lua:3</a>', 1, true), greet)
    test.ok(files["source/tests/greet_check.lua.html"], "the call's file has its source page")
    test.ok(greet:find('<a href="guide.intro.html">Getting started</a>', 1, true), "mentioned in the guide")
  end)
end)

-- The script that starts every page (layout.lt) moves a directory's URL to its slash and must never loop on a host
-- with "pretty URLs", which serves all.html at /all: only an index.html is given a slash, and a URL the script left is
-- not left twice.
test("the head script never loops: a slash only for an index page, and a URL is left once", function()
  with_site(function(dir)
    local r = doc(PROJECT, "-o", dir)
    test.eq(r.code, 0, r.stderr)
    local files = tree(dir)
    local function script(name)
      local text = assert(files[name], name):match("<script>\n(.-)</script>")
      return assert(text, "the head script of " .. name)
    end
    for _, name in ipairs({ "index.html", "all.html", "greet.html", "guide.intro.html", "source/src/greet.lua.html" }) do
      local text = script(name)
      local index = name:match("[^/]*$") == "index.html"
      test.ok(text:find('l.protocol !== "file:" && ' .. tostring(index) .. " &&", 1, true),
        name .. (index and " is a directory's page" or " has a name of its own: no slash is added"))
      test.ok(text:find("sessionStorage.getItem", 1, true) and text:find("window.name", 1, true), name .. ": the guard")
      test.ok(text:find("if (!seen) l.replace(", 1, true), name .. ": it redirects only when the URL was not left before")
      test.ok(not text:find("http", 1, true), name .. ": relative, nothing absolute")
    end
  end)
end)

-- Every relative link of every page of `files` resolves to a file of the
-- site, and its anchor to an id of that page; nothing is absolute.
local function check_links(files)
  local ids = {}
  for name, text in pairs(files) do
    if name:match("%.html$") then
      ids[name] = {}
      for id in text:gmatch('id="([^"]+)"') do ids[name][id] = true end
    end
  end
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
          end
        end
      end
    end
  end
end

test("every relative link resolves inside the site; nothing is absolute", function()
  with_site(function(dir)
    doc(PROJECT, "-o", dir)
    check_links(tree(dir))
  end)
end)

-- The directory `luna --tour` serves, next to the luna under test (found as
-- luna finds its prefix: up to three levels).
local function tour_dir()
  local dir = LUNA:match("^(.*)/[^/]*$") or "."
  for _ = 1, 4 do
    -- (Real: fs.walk's paths have no `..`, and tree cuts the prefix by length.)
    if fs.is_dir(dir .. "/lib/luna/docs") then return fs.realpath(dir .. "/lib/luna/docs") end
    dir = dir .. "/.."
  end
  return nil
end

-- The site is not part of `xmake`'s default build: without a current one the test is skipped, and says so.
local site_current, site_why = tour.current()
local site_test = site_current and test or function(name, fn) test.skip(name .. " (" .. site_why .. ")", fn) end

site_test("luna's documentation (lib/luna/docs): the guides and a page per @std module, links resolved", function()
  local dir = assert(tour_dir(), "lib/luna/docs: run `xmake tour`")
  local files = stored_tree(dir)
  test.ok(files["std.fs.html"] and files["std.fs.html"]:find('id="@std.fs.read"', 1, true))
  test.ok(files["std.fs.file.html"])
  -- A type is shown under its module's name, its anchors kept.
  test.ok(files["std.fs.file.html"]:find("<h1>@std.fs.file", 1, true), "the type's title")
  test.ok(files["index.html"]:find("<title>luna", 1, true), "titled luna")
  local guides = 0
  for name in pairs(files) do
    if name:match("^guide%.") then guides = guides + 1 end
  end
  test.ok(guides > 20, "the guides of docs/: " .. guides)
  -- Every link is relative: the site works under any path (/docs).
  for name, text in pairs(files) do
    if name:match("%.html$") then
      test.ok(not text:find(' href="/', 1, true) and not text:find(' src="/', 1, true), name)
    end
  end
  check_links(files)
  -- Stored compressed, except what `luna --llms` points agents at; the sources
  -- are shared by every language.
  test.ok(fs.is_file(dir .. "/std.fs.html.br"), "pages are stored compressed")
  test.eq(fs.exists(dir .. "/std.fs.html"), false)
  test.ok(fs.is_file(dir .. "/llms.txt") and fs.is_file(dir .. "/llms-full.txt"), "llms*.txt as they are")
  test.ok(fs.is_file(dir .. "/std.fs.md") and fs.is_file(dir .. "/guide.start.hello.md"), "the root's Markdown as it is")
  test.eq(fs.exists(dir .. "/es/source"), false)
  test.eq(fs.exists(dir .. "/es/source/fs/fs.lua.html.br"), false)
  test.ok(files["es/std.fs.html"]:find('href="../source/fs/fs.lua.html#L', 1, true), "es links to the root's sources")
  test.ok(files["source/fs/fs.lua.html"]:find("<h1>", 1, true))
end)

test("the tour's plain build: no compressed file, links resolve, sources shared", function()
  with_site(function(dir)
    local r = assert(process.run({ LUNA, "run", "scripts/tour.lua", dir .. "/site", "--plain" }, {
      clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 900,
    }))
    test.eq(r.code, 0, r.stderr)
    local files = tree(dir .. "/site")
    local count = 0
    for name, text in pairs(files) do
      count = count + 1
      test.ok(not name:match("%.br$") and not name:match("%.gz$"), name)
      test.ok(not name:match("^%a%a/source/"), name)
    end
    test.ok(count > 1000, "files: " .. count)
    test.ok(files["std.fs.html"] and files["es/std.fs.html"] and files["source/fs/fs.lua.html"])
    test.ok(files["es/std.fs.md"] == nil, "the reference's Markdown is the root's")
    test.ok(files["es/std.fs.html"]:find('href="../std.fs.md"', 1, true), "es copies the root's Markdown")
    test.ok(files["llms.txt"] and files["llms-full.txt"])
    check_links(files)
  end)
end)

test("two builds from two places are the same bytes; a file no longer made is removed", function()
  with_site(function(a)
    with_site(function(b)
      doc(PROJECT, "-o", a)
      doc(PROJECT .. "/src", "-o", b) -- from another directory of the project
      test.eq(tree(a), tree(b))
      assert(fs.write(b .. "/stale.html", "x"))
      local manifest = assert(fs.read(b .. "/_luna/manifest.txt"))
      assert(fs.write(b .. "/_luna/manifest.txt", manifest .. "stale.html\n"))
      doc(PROJECT, "-o", b)
      test.eq(fs.is_file(b .. "/stale.html"), false)
      test.ok(fs.is_file(b .. "/index.html"))
    end)
  end)
end)

test("[doc]: the interface's language, the system's fonts, the accent", function()
  with_site(function(dir)
    local project = dir .. "/project"
    for name, text in pairs(tree(PROJECT)) do assert(fs.write(project .. "/" .. name, text, { parents = true })) end
    assert(fs.write(project .. "/Luna.toml", '[package]\nname = "greeter"\nversion = "0.1.0"\n\n'
      .. '[doc]\nlanguage = "es"\nfonts = "system"\naccent = "#aa3355"\n'))
    local r = doc(project)
    test.eq(r.code, 0, r.stderr)
    local files = tree(project .. "/dist/doc")
    test.ok(files["greet.html"]:find('<html lang="es" class="fonts-system">', 1, true))
    test.ok(files["greet.html"]:find("Parámetro", 1, true))
    test.ok(files["greet.html"]:find("--accent: #aa3355", 1, true))
    test.eq(files["_luna/fonts/LICENSE-IBM-Plex-Sans.txt"], nil)
  end)
end)

posix("a stale file behind a link out of the site is neither removed nor written through", "symbolic links", function()
  with_site(function(dir)
    local outside = assert(fs.realpath(assert(fs.temp_dir())))
    assert(fs.write(outside .. "/secret.txt", "keep"))
    assert(fs.mkdir(dir .. "/_luna", { parents = true }))
    assert(fs.symlink(outside, dir .. "/evil"))
    assert(fs.write(dir .. "/_luna/manifest.txt", "evil/secret.txt\n"))
    local r = doc(PROJECT, "-o", dir)
    local kept = fs.read(outside .. "/secret.txt")
    fs.remove(outside, { recursive = true })
    test.eq(r.code, 0, r.stderr)
    test.eq(kept, "keep")
  end)
end)

test("inside luna's src/std, luna doc is @std's reference, in the terminal: no site is written", function()
  with_site(function(dir)
    local r = assert(process.run({ LUNA, "doc" }, {
      cwd = fs.realpath("src/std"),
      clear_env = true,
      env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") },
      timeout = 300,
    }))
    test.eq(r.code, 0, r.stderr)
    test.ok(r.stdout:find("`@std.fs`", 1, true), r.stdout)
    test.eq(fs.exists("src/std/dist"), false)
    r = doc("src/std", "-o", dir)
    test.eq(r.code, 1)
    test.ok(r.stderr:find("E0718", 1, true), r.stderr)
    test.eq(#assert(fs.list(dir)), 0, "nothing written")
  end)
end)

test("the sidebar groups the guides of a directory under a heading of their own", function()
  with_site(function(dir)
    local r = doc(PROJECT, "-o", dir)
    test.eq(r.code, 0, r.stderr)
    local page = fs.read(dir .. "/index.html")
    local guides, advanced = page:find("<h2>Guides</h2>", 1, true), page:find("<h2>advanced</h2>", 1, true)
    test.ok(guides and advanced and guides < advanced, "Guides, then the advanced/ section")
    test.ok(page:find('href="guide.advanced.tips.html"', advanced, true), "tips.md under advanced")
  end)
end)
