-- Other sites' names (internals/specs/luna-doc.md): a site's inventory
-- (_luna/links.js) and `[doc] links`, which links names whose first part
-- is a key to that site: checked against its inventory for a file:// URL,
-- to its root otherwise.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local links = require("luna.cmd.doc.links")

local LUNA = os.getenv("LUNA") or assert(env.executable())

local function luna(cwd, ...)
  return assert(process.run({ LUNA, ... }, {
    cwd = cwd, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

test("an inventory is JavaScript a page can load and luna can read", function()
  local js = links.inventory_js({ ["greet.hello"] = "greet.html#greet.hello", greet = "greet.html" })
  test.eq(js, 'window.lunaLinks = {\n"greet":"greet.html",\n"greet.hello":"greet.html#greet.hello"\n};\n')
  test.eq(links.parse(js), { greet = "greet.html", ["greet.hello"] = "greet.html#greet.hello" })
  test.eq(links.parse("nope"), nil)
end)

test("a resolver: a file:// site's names by its inventory, another URL's to its root", function()
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.write(dir .. "/_luna/links.js", links.inventory_js({ ["greet.hello"] = "greet.html#greet.hello" }),
    { parents = true }))
  local resolve = links.resolver({ lib = "file://" .. dir, web = "https://example.com/docs" })
  test.eq({ resolve("lib.greet.hello") }, { "file://" .. dir .. "/greet.html#greet.hello", true })
  test.eq({ resolve("lib.nope") }, { nil, true })
  test.eq({ resolve("web.List") }, { "https://example.com/docs/", true })
  test.eq({ resolve("other.x") }, { nil, false })
  fs.remove(dir, { recursive = true })
end)

test("a project's site links to another site's names; a name that site lacks is broken-doc-link", function()
  local lib = assert(fs.realpath(assert(fs.temp_dir())))
  local app = assert(fs.realpath(assert(fs.temp_dir())))
  assert(fs.write(lib .. "/Luna.toml", '[package]\nname = "lib"\nversion = "0.1.0"\n'))
  assert(fs.write(lib .. "/src/greet.lua", "local greet = {}\n\n--- Hello.\nfunction greet.hello() end\n\n"
    .. "function greet._private() end\n\nreturn greet\n", { parents = true }))
  local r = luna(lib, "doc", "-o", lib .. "/site")
  test.eq(r.code, 0, r.stderr)
  local inventory = links.parse(fs.read(lib .. "/site/_luna/links.js") or "")
  test.eq(inventory["greet.hello"], "greet.html#greet.hello")
  test.eq(inventory["greet._private"], nil)
  assert(fs.write(app .. "/Luna.toml", '[package]\nname = "app"\nversion = "0.1.0"\n\n[doc]\nlinks = { lib = "file://'
    .. lib .. '/site" }\n'))
  assert(fs.write(app .. "/src/app.lua", "local app = {}\n\n--- Uses [`lib.greet.hello`] and [`lib.greet.nope`].\n"
    .. "function app.run() end\n\nreturn app\n", { parents = true }))
  r = luna(app, "doc", "-o", app .. "/site")
  local page = fs.read(app .. "/site/app.html") or ""
  fs.remove(lib, { recursive = true })
  fs.remove(app, { recursive = true })
  test.eq(r.code, 0, r.stderr)
  test.ok(page:find('href="file://' .. lib .. '/site/greet.html#greet.hello"', 1, true), page)
  test.ok(r.stderr:find("lib.greet.nope", 1, true), r.stderr)
  test.ok(not r.stderr:find("`lib.greet.hello` names", 1, true), r.stderr)
end)
