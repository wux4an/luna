-- Luna.toml's [dependencies]: rewritten in place, the rest byte for byte.
local fs = require("@std.fs")
local test = require("@std.test")
local manifest = require("luna.cmd.deps.manifest")

local BASE = [[
# my project
[package]
name = "app"   # the name
version = "0.1.0"

[build]
entry = "src/main.lua"

[dependencies]
"github.com/kikito/inspect.lua" = "v3.1.3"   # pretty printing
# the json one
"github.com/rxi/json.lua" = "v0.1.2"

[test]
timeout = 30
]]

test("an entry is added in its place, sorted, the rest untouched", function()
  local text = assert(manifest.apply(BASE, { set = { ["codeberg.org/ana/strings"] = '{ commit = "4f1c0de2" }' } }))
  -- sorted: codeberg, then github's kikito (with its comment), then rxi (with its comment)
  test.eq(text, [[
# my project
[package]
name = "app"   # the name
version = "0.1.0"

[build]
entry = "src/main.lua"

[dependencies]
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"   # pretty printing
# the json one
"github.com/rxi/json.lua" = "v0.1.2"

[test]
timeout = 30
]])
end)

test("a changed value keeps the entry's comment; the same value changes nothing", function()
  test.eq(
    assert(manifest.apply(BASE, { set = { ["github.com/kikito/inspect.lua"] = '"v3.2.0"' } })):match(
      '"github.com/kikito/inspect.lua" = [^\n]*'),
    '"github.com/kikito/inspect.lua" = "v3.2.0"  # pretty printing')
  local same = assert(manifest.apply(BASE, { set = { ["github.com/rxi/json.lua"] = '"v0.1.2"' } }))
  test.ok(same:find('# the json one\n"github.com/rxi/json.lua" = "v0.1.2"\n\n[test]', 1, true), same)
  local sorted = assert(manifest.apply(BASE, { set = {} }))
  test.eq(assert(manifest.apply(sorted, { set = {} })), sorted, "sorted already: the same bytes")
end)

test("removing an entry takes its comment lines; text outside never moves", function()
  local text = assert(manifest.apply(BASE, { remove = { "github.com/rxi/json.lua" } }))
  test.eq(text, BASE:gsub('# the json one\n"github.com/rxi/json.lua" = "v0.1.2"\n', ""))
  test.eq(assert(manifest.apply(BASE, { remove = { "nothing" } })):sub(1, #"# my project"), "# my project")
end)

test("no table: it is added at the end", function()
  local text = 'name = "x"\n[package]\nname = "app"\nversion = "0.1.0"\n'
  local out = assert(manifest.apply(text, { set = { ["github.com/a/a"] = '"1"' } }))
  test.eq(out, text .. '\n[dependencies]\n"github.com/a/a" = "1"\n')
  test.eq(assert(manifest.apply(text, { remove = { "x" } })), text, "nothing to remove, nothing added")
end)

test("a file without a final newline keeps that", function()
  local text = '[package]\nname = "a"\n\n[dependencies]\n"github.com/a/b" = "1"'
  test.eq(assert(manifest.apply(text, { set = { ["github.com/a/a"] = '"2"' } })),
    '[package]\nname = "a"\n\n[dependencies]\n"github.com/a/a" = "2"\n"github.com/a/b" = "1"')
end)

test("a table with no entries gets them", function()
  local out = assert(manifest.apply("[dependencies]\n\n[test]\ntimeout = 1\n", { set = { ["github.com/a/a"] = '"1"' } }))
  test.eq(out, '[dependencies]\n"github.com/a/a" = "1"\n\n[test]\ntimeout = 1\n')
end)

test("forms luna cannot edit are E1206", function()
  local cases = {
    '[package]\nname = "a"\ndependencies = { "github.com/a/x" = "1" }\n',
    "[dependencies.sub]\nx = 1\n",
    'dependencies.x = "1"\n',
    '[dependencies]\n"github.com/a/x" = [\n  "1",\n]\n',
    '[dependencies]\n"github.com/a/x" = "1" extra\n',
    '[dependencies]\n"github.com/a/x" = "1"\n[dependencies]\n',
  }
  for i, text in ipairs(cases) do
    local out, message, code = manifest.apply(text, { set = { ["github.com/a/y"] = '"1"' } })
    test.eq({ out, code }, { nil, "E1206" }, ("case %d %s"):format(i, tostring(message)))
  end
end)

test("write: only when it changes", function()
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/Luna.toml", BASE))
  test.eq(assert(manifest.write(dir, { set = { ["github.com/a/a"] = '"1"' } })), true)
  test.eq((manifest.write(dir, { set = { ["github.com/a/a"] = '"1"' } })), false)
  test.ok(assert(fs.read(dir .. "/Luna.toml")):find('"github.com/a/a" = "1"', 1, true))
  fs.remove(dir, { recursive = true })
end)

test.describe("what is written is read back as meant (review findings M6)", function()
  local toml = require("@std.toml")
  local SET = { ["github.com/a/b"] = '"v1.0.0"' }

  local function deps(text)
    local decoded = assert(toml.decode(text))
    return decoded.dependencies
  end

  test("a quoted header is the table: no second [dependencies] is appended", function()
    for _, header in ipairs({ '["dependencies"]', "['dependencies']", '[ "dependencies" ] # note' }) do
      local text = assert(manifest.apply('[package]\nname = "x"\n\n' .. header .. '\n"github.com/c/d" = "v2.0.0"\n',
        { set = SET }))
      test.eq(deps(text), { ["github.com/a/b"] = "v1.0.0", ["github.com/c/d"] = "v2.0.0" }, text)
      local _, count = text:gsub("dependencies", "")
      test.eq(count, 1, text)
    end
  end)

  test("a key written with escapes is the same entry", function()
    local text = assert(manifest.apply('[dependencies]\n"github.com/\\u0061/b" = "v0.1.0"\n',
      { set = { ["github.com/a/b"] = '"v1.2.0"' } }))
    test.eq(deps(text), { ["github.com/a/b"] = "v1.2.0" }, text)
    text = assert(manifest.apply('[dependencies]\n"github.com/\\u0061/b" = "v0.1.0"\n', { remove = { "github.com/a/b" } }))
    test.eq(deps(text), {}, text)
  end)

  test("an entry that is not touched keeps its line as written", function()
    local text = assert(manifest.apply('[dependencies]\n"github.com/c/d"   =   "v2.0.0"  # mine\n', { set = SET }))
    test.ok(text:find('"github.com/c/d"   =   "v2.0.0"  # mine', 1, true), text)
  end)

  test("CRLF files keep their line ends, new lines included", function()
    local text = assert(manifest.apply(
      '[package]\r\nname = "x"\r\n\r\n[dependencies]\r\n"github.com/c/d" = "v2.0.0"\r\n',
      { set = SET }))
    test.ok(not text:find("[^\r]\n"), (text:gsub("\r", "<CR>")))
    test.eq(deps(text), { ["github.com/a/b"] = "v1.0.0", ["github.com/c/d"] = "v2.0.0" })
    -- a table added at the end of a CRLF file
    text = assert(manifest.apply('[package]\r\nname = "x"\r\n', { set = SET }))
    test.ok(not text:find("[^\r]\n"), (text:gsub("\r", "<CR>")))
    test.eq(deps(text), { ["github.com/a/b"] = "v1.0.0" })
    -- an LF file stays LF
    text = assert(manifest.apply('[package]\nname = "x"\n', { set = SET }))
    test.ok(not text:find("\r", 1, true))
  end)

  test("a [dependencies] inside a multi-line string is E1206 and gives nothing", function()
    local out, message, code = manifest.apply('[package]\nname = "x"\ndescription = """\n[dependencies]\n"""\n',
      { set = SET })
    test.eq({ out, code }, { nil, "E1206" }, message)
  end)

  test("a text that is not TOML is E1206", function()
    local out, _, code = manifest.apply("[package\nname = ", { set = SET })
    test.eq({ out, code }, { nil, "E1206" })
  end)
end)
