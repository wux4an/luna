-- luna doc's pages (luna.cmd.doc.site): a module's and a type's page of the
-- fixture project against their snapshots, and every link inside a page.
local test = require("@std.test")
local model = require("luna.cmd.doc.model")
local site = require("luna.cmd.doc.site")
local config = require("luna.cmd.lib.config")

local DIR = require("luna.internal").prefix() .. "/lib/luna/doc"

local function pages()
  local root = assert(config.find("tests/doc/fixtures/project"))
  local m = assert(model.build({ project = assert(config.load(root)) }))
  return site.pages(m, { title = "greeter", version = "0.1.0", dir = DIR })
end

test("a module's page and a type's page", function()
  local p = pages()
  test.snapshot(p["greet.html"], "greet.html")
  test.snapshot(p["User.case.html"], "User.case.html")
end)

test("a page for every module and type, named after it", function()
  local names = {}
  for name in pairs(pages()) do names[#names + 1] = name end
  table.sort(names)
  test.eq(names,
    { "Person.html", "User.case.html", "counter.html", "greet.html", "slug.html", "src_main.lua.html", "user.html" })
end)

test("every #anchor of a page is an id of that page, every page link is a page", function()
  local p = pages()
  for name, text in pairs(p) do
    local ids = {}
    for id in text:gmatch('id="([^"]+)"') do ids[id] = true end
    for href in text:gmatch('href="([^"]+)"') do
      local page, anchor = href:match("^([^#]*)#?(.*)$")
      if page == "" then
        test.ok(ids[anchor], name .. ": #" .. anchor)
      elseif page:match("%.html$") and not page:match("^source/") and page ~= "index.html" and page ~= "all.html"
        and page ~= "search.html" then
        test.ok(p[page], name .. ": " .. href)
      end
    end
  end
end)

test("a guide's contents: its h2 and h3 headings with unique ids; fewer than two headings, no list", function()
  local root = assert(config.find("tests/doc/fixtures/project"))
  local m = assert(model.build({ project = assert(config.load(root)) }))
  local guides = assert(require("@std.fs").realpath("tests/doc/fixtures/guides/docs"))
  local p = site.build(m, { title = "greeter", version = "0.1.0", dir = DIR, guides = guides }).files
  local shell = p["guide.shell.html"]
  test.ok(shell:find('<aside class="toc"', 1, true), "the guide has a contents list")
  test.ok(shell:find('<h2 id="setup">Setup</h2>', 1, true), "the first Setup")
  test.ok(shell:find('<h2 id="setup-2">Setup</h2>', 1, true), "a second Setup gets its own id")
  test.ok(shell:find('<h3 id="run">Run</h3>', 1, true), "h3")
  local list = shell:match('<aside class="toc".-</aside>')
  test.ok(list:find('<a href="#setup">Setup</a>', 1, true) and list:find('<a href="#setup-2">Setup</a>', 1, true)
    and list:find('<a href="#run">Run</a>', 1, true), "the list links them")
  test.ok(not list:find("fourth", 1, true), "a fourth-level heading is not listed")
  test.ok(not p["guide.short.html"]:find('<aside class="toc"', 1, true), "one heading: no list")
  test.ok(p["guide.shell.html"]:find('<pre class="code sh"><code><span class="tk-keyword">export</span>', 1, true),
    "a guide's sh block is highlighted")
end)
