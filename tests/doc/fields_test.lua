-- luna doc for the docs of @std (internals/specs/luna-doc.md): a `---@field`'s
-- own block of prose, links between guides as .md paths, a module comment
-- that starts with `@`, fences inside a longer fence, prose above a class.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local doctest = require("luna.cmd.doc.doctest")
local model = require("luna.cmd.doc.model")
local config = require("luna.cmd.lib.config")

local LUNA = os.getenv("LUNA") or assert(env.executable())

local function luna(cwd, ...)
  return assert(process.run({ LUNA, ... }, {
    cwd = cwd, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

-- A project of `files` in a temporary directory, given to `fn`.
local function with_project(files, fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.write(dir .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n'))
  for name, text in pairs(files) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

local THING = table.concat({
  "-- @m: things.", "local m = {}", "",
  "---A thing.", "---@class m.thing", "---@field size integer how big it is",
  "---Reads `n` bytes.", "---", "---```lua", "---print(1 + 1) --> 3", "---```",
  "---@field read fun(self: m.thing, n: integer): string the bytes", "",
  "---Makes a thing.", "---@return m.thing", "function m.new() return {} end", "", "return m", "",
}, "\n")

test("a ---@field's prose above it is its docs, its example a doctest; the type keeps none of it", function()
  with_project({ ["src/m.lua"] = THING }, function(dir)
    local m = assert(model.build({ project = assert(config.load(dir)) }))
    local _, read = model.find(m, "m.thing:read")
    test.ok(read and read.doc:find("Reads `n` bytes.", 1, true), read and read.doc)
    local _, thing = model.find(m, "m.thing")
    test.ok(not thing.doc:find("Reads", 1, true), thing.doc)
    local _, mod = model.find(m, "m")
    test.eq(mod.doc, "@m: things.")
    local r = luna(dir, "doc", "--check")
    test.eq(r.code, 1)
    test.ok(r.stdout:find("doc: m.thing:read (block 1)", 1, true), r.stdout)
    test.ok(r.stdout:find("expected 3", 1, true), r.stdout)
  end)
end)

test("a guide's link to another .md file is that guide's page, in the site and in the .md copies", function()
  with_project({
    ["src/m.lua"] = "local m = {}\nreturn m\n",
    ["docs/index.md"] = "# Home\n\nSee [the tour](tour/start.md).\n",
    ["docs/tour/start.md"] = "# Start\n\nBack [home](../index.md), [next](next.md#part), [gone](nope.md).\n",
    ["docs/tour/next.md"] = "# Next\n",
  }, function(dir)
    test.eq(luna(dir, "doc", "-o", "site").code, 0)
    local page = fs.read(dir .. "/site/guide.tour.start.html")
    test.ok(page:find('href="index.html"', 1, true), "home")
    test.ok(page:find('href="guide.tour.next.html#part"', 1, true), "next, with its anchor")
    test.ok(page:find('href="nope.md"', 1, true), "a file that is no guide stays")
    test.ok(fs.read(dir .. "/site/guide.tour.start.md"):find("(guide.tour.next.md#part)", 1, true), "the .md copy")
  end)
end)

test("a fence closes only with one at least as long", function()
  local blocks = doctest.blocks({ "````lua", "local s = [[", "```", "]]", "````" }, 1)
  test.eq(#blocks, 1)
  test.eq(#blocks[1].lines, 3)
  test.eq(doctest.hide("````lua\n# x()\n```\n````\n"), "````lua\n```\n````\n")
end)

test("missing-doc: the prose above a table's ---@class is its docs", function()
  with_project({
    ["src/m.lua"] = "local m = {}\n\n---Cursor moves.\n---@class m.cursor\nm.cursor = {}\n\nm.bare = {}\n\nreturn m\n",
  }, function(dir)
    local r = luna(dir, "lint", "-W", "doc", "--format", "short", "src/m.lua")
    test.ok(not r.stdout:find("m.cursor", 1, true), r.stdout)
    test.ok(r.stdout:find("m.bare", 1, true), r.stdout)
  end)
end)

test("missing-doc wants the metamethods a user relies on, not the implementation ones (D36)", function()
  with_project({
    ["src/m.lua"] = "local m = {}\n\nm.__index = m\nm.__gc = function() end\nm.__eq = function() return true end\n"
      .. "---Shown.\nm.__tostring = function() return '' end\n\nreturn m\n",
  }, function(dir)
    local r = luna(dir, "lint", "-W", "doc", "--format", "short", "src/m.lua")
    test.ok(r.stdout:find("`m.__eq` is public and has no docs", 1, true), r.stdout)
    test.ok(not r.stdout:find("`m.__tostring` is public and has no docs", 1, true), r.stdout)
    test.ok(not r.stdout:find("`m.__index` is public and has no docs", 1, true), r.stdout)
    test.ok(not r.stdout:find("`m.__gc` is public and has no docs", 1, true), r.stdout)
  end)
end)

test("a name breaks after its dots, never at an underscore", function()
  local html = require("luna.cmd.doc.html")
  test.eq(html.breakable("std.archive.extract_options"), "std.<wbr>archive.<wbr>extract_options")
end)

test("TOML is highlighted: tables, keys, strings, numbers, dates, booleans, comments; escaped", function()
  local html = require("luna.cmd.doc.html")
  local out = html.toml('[build]\nentry = "src/<a>.lua" # main\nn = 3\nok = true\nat = 1979-05-27 07:32:00Z\n')
  test.ok(out:find('<span class="tk-type">build</span>', 1, true), out)
  test.ok(out:find('<span class="tk-function">entry</span>', 1, true), out)
  test.ok(out:find('<span class="tk-string">&quot;src/&lt;a&gt;.lua&quot;</span>', 1, true), out)
  test.ok(out:find('<span class="tk-comment"># main</span>', 1, true), out)
  test.ok(out:find('<span class="tk-number">3</span>', 1, true), out)
  test.ok(out:find('<span class="tk-literal">true</span>', 1, true), out)
  test.ok(out:find('<span class="tk-number">1979-05-27 07:32:00Z</span>', 1, true), out)
end)

test("[doc.theme]: colours by name for the light and dark themes; unknown names and non-colours refused", function()
  local theme = require("luna.cmd.doc.theme")
  local base = { package = { name = "p", version = "0.1.0" } }
  local function doc(t)
    local value = { package = base.package, doc = { theme = t } }
    return config.validate(value)
  end
  local ok = assert(doc({ accent = "#c2185b", dark = { background = "#282a36", keyword = "#bd93f9" } }))
  local css = assert(theme.css(ok.doc.theme))
  test.ok(css:find(':root[data-theme="light"] { --accent: #c2185b; --sig: #c2185b; }', 1, true), css)
  test.ok(
    css:find(':root[data-theme="dark"] { --bg: #282a36; --tk-keyword: #bd93f9; --tk-keyword2: #bd93f9; }', 1, true), css)
  local _, err, code = doc({ accnt = "#fff" })
  test.eq(code, "E0602", err)
  _, err, code = doc({ dark = { accent = "red;} body{display:none" } })
  test.eq(code, "E0603", err)
  test.eq(theme.css({}), nil)
end)
