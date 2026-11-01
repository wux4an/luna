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
  test.snapshot(p["User.html"], "User.html")
end)

test("a page for every module and type, named after it", function()
  local names = {}
  for name in pairs(pages()) do names[#names + 1] = name end
  table.sort(names)
  test.eq(names,
    { "Person.html", "User.html", "counter.html", "greet.html", "slug.html", "src_main.lua.html", "user.html" })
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
