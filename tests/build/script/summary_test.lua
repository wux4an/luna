-- build.summary{…} and the output of an install-only build (internals/specs/build-output.md): the script says
-- what it made, luna writes the line. What these tests see is a pipe: plain lines, no live line, no colors.
local fs = require("@std.fs")
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

local NOENTRY = '[package]\nname = "orbit"\nversion = "0.3.0"\n[build]\nentry = false\n'

local function script(code, files)
  files = files or {}
  files["Luna.toml"] = files["Luna.toml"] or NOENTRY
  files["build.lua"] = 'local build = require("@std.build")\nlocal color = require("@std.color")\n' .. code
  return project(files)
end

test("an install-only build says so in the new style", function()
  local dir = script('build.install("data/a.txt", "out/a.txt")\n', { ["data/a.txt"] = "A" })
  local r = luna({ "build" }, dir)
  test.eq(r.code, 0, r.stderr)
  local lines = {}
  for line in r.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line end
  test.eq(#lines, 3, r.stdout)
  test.ok(lines[1]:find("^☾ luna build  orbit 0%.3%.0 · speed · linux/"), lines[1])
  test.eq(lines[2], "  ✓ build.lua   1 file")
  test.ok(lines[3]:find("^● installed 1 file in .*dist %(linux/%w+, speed%)$"), lines[3])
  test.ok(not r.stdout:find("\27", 1, true))
end)

test("-q prints nothing", function()
  local dir = script('build.install("data/a.txt", "out/a.txt")\nbuild.summary({ made = "site" })\n',
    { ["data/a.txt"] = "A" })
  local r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "")
  test.eq(r.stderr, "")
end)

test("build.summary builds the line from its fields", function()
  local dir = script('build.summary({ made = "site", count = 12, unit = "pages", into = "dist", ' ..
    'link = "dist/index.html" })\n')
  local r = luna({ "build" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("● built site: 12 pages in dist\n  dist/index.html\n", 1, true), r.stdout)
  test.ok(not r.stdout:find("installed", 1, true))
end)

test("a message is the project's sentence, and its colors stay on a terminal only", function()
  local dir = script('build.summary({ made = "site", count = 12, unit = "pages", into = "dist", message = ' ..
    '"{made} ready: " .. color.paint("{count}", { fg = "green" }, 16) .. " {unit} in {into}" })\n')
  local r = luna({ "build" }, dir, { FORCE_COLOR = "1" })
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("● site ready: 12 pages in dist\n", 1, true), r.stdout)
  test.ok(not r.stdout:find("\27", 1, true), "a pipe has no colors")
end)

test("the text of a script never moves the cursor", function()
  local dir = script('build.summary({ made = "a\\27[2Jb\\27]0;title\\7", link = "x\\ry" })\n')
  local r = luna({ "build" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(not r.stdout:find("\27", 1, true), r.stdout)
  test.ok(not r.stdout:find("\r", 1, true))
end)

test("the summary is kept with the results: a second run says it too", function()
  local dir = script('build.summary({ made = "site", count = 2, unit = "pages" })\n')
  for _ = 1, 2 do
    local r = luna({ "build" }, dir)
    test.eq(r.code, 0, r.stderr)
    test.ok(r.stdout:find("● built site: 2 pages\n", 1, true), r.stdout)
  end
end)

test("a wrong call is an error with the script's line", function()
  local cases = {
    { "build.summary({ count = 1 })", "at least made" },
    { 'build.summary("site")', "at least made" },
    { 'build.summary({ made = "x", extra = "y" })', "extra" },
    { 'build.summary({ made = "x", count = "1" })', "count" },
    { 'build.summary({ made = "x", message = "{nope}" })', "{nope}" },
    { 'build.summary({ made = "x" })\nbuild.summary({ made = "y" })', "once" },
  }
  for _, case in ipairs(cases) do
    local dir = script(case[1] .. "\n")
    local r = luna({ "build" }, dir)
    test.eq(r.code, 1, case[1])
    test.ok(r.stderr:find("build.lua:3", 1, true) or r.stderr:find("build.lua:4", 1, true), r.stderr)
    test.ok(r.stderr:find(case[2], 1, true), r.stderr)
  end
end)

test("a build of a program has the steps, the closing line and the script's summary", function()
  local dir = script('build.summary({ made = "docs", count = 1, unit = "page" })\n', {
    ["Luna.toml"] = '[package]\nname = "orbit"\nversion = "0.3.0"\n',
    ["src/main.lua"] = 'print("hi")\n',
  })
  local r = luna({ "build" }, dir)
  test.eq(r.code, 0, r.stderr)
  local out = r.stdout
  local at = 1
  for _, pattern in ipairs({
    "☾ luna build  orbit 0%.3%.0 · speed · linux/%w+\n",
    "  ✓ build%.lua\n",
    "  ✓ resolve     lua: src/main%.lua %+ 0 modules",
    "  ✓ compile     %d+ objects?\n",
    "  ✓ link        %d+ KB\n",
    "● built orbit 0%.3%.0 in [%d.]+ s\n",
    "  dist/orbit   %d+ KB\n",
    "● built docs: 1 page\n",
  }) do
    local s, e = out:find(pattern, at)
    test.ok(s, ("%q not found in order in:\n%s"):format(pattern, out))
    at = e + 1
  end
  test.ok(fs.is_file(dir .. "/dist/orbit"))
end)
