-- luna fmt's driver (luna.cmd.fmt.format): one LuaLS formats every file
-- with luna's script, to a fixed point; nothing is written here.
local fs = require("@std.fs")
local test = require("@std.test")
local format = require("luna.cmd.fmt.format")
local style = require("luna.cmd.fmt.style")

local DEFAULT = (style.resolve(nil))

local function files(map)
  local dir = assert(fs.temp_dir())
  local list = {}
  for name, text in pairs(map) do
    assert(fs.write(dir .. "/" .. name, text))
    list[#list + 1] = dir .. "/" .. name
  end
  table.sort(list)
  return dir, list
end

test("the default style, every status, one LuaLS for every file", function()
  local dir, list = files({
    ["a.lua"] = "local t = {a=1,b=2}\nlocal function f ( x ) return x..'y' end\nprint (f'z')\n",
    ["b.lua"] = "local t = { a = 1 }\nprint(t)\n",
    ["c.lua"] = "local x = = 1\n",
  })
  local results = assert(format.files(list, DEFAULT))
  test.eq(results[dir .. "/a.lua"], {
    status = "ok",
    original = "local t = {a=1,b=2}\nlocal function f ( x ) return x..'y' end\nprint (f'z')\n",
    text = "local t = { a = 1, b = 2 }\n"
      .. 'local function f(x) return x .. "y" end\nprint(f("z"))\n',
  })
  test.eq(results[dir .. "/b.lua"], { status = "unchanged", original = "local t = { a = 1 }\nprint(t)\n" })
  test.eq(results[dir .. "/c.lua"], { status = "parse", original = "local x = = 1\n" })
  test.eq(fs.read(dir .. "/a.lua"), "local t = {a=1,b=2}\nlocal function f ( x ) return x..'y' end\nprint (f'z')\n",
    "the driver writes nothing")
  fs.remove(dir, { recursive = true })
end)

test("a result is a fixed point: formatted again, it does not change", function()
  local long = "with_session({ ['main.lua'] = 'print(\"broken\"\\n' }, { 'run', '--watch', 'main.lua' }, "
    .. "function(session, write)\n    session:expect('exited with code 1')\n    write('main.lua', 'x')\nend)\n"
  local dir, list = files({ ["a.lua"] = long })
  local first = assert(format.files(list, DEFAULT))[list[1]]
  test.eq(first.status, "ok")
  assert(fs.write(list[1], first.text))
  test.eq(assert(format.files(list, DEFAULT))[list[1]].status, "unchanged")
  fs.remove(dir, { recursive = true })
end)

test("the style's options reach the formatter", function()
  local dir, list = files({ ["a.lua"] = "local t = {a=1}\nif x then\n  y()\nend\n" })
  local options = style.resolve({ indent_size = 4, space_around_table_field_list = false })
  test.eq(assert(format.files(list, options))[list[1]].text, "local t = {a = 1}\nif x then\n    y()\nend\n")
  fs.remove(dir, { recursive = true })
end)

test("a result that is not the same program is refused: broken", function()
  local dir, list = files({
    ["long.lua"] = "local s = [[two spaces:  \n]]\nprint(s)\n",
    ["minus.lua"] = "local d = a - -b\n",
  })
  local results = assert(format.files(list, DEFAULT))
  test.eq(results[list[1]].status, "broken", "trailing spaces inside a long string")
  test.eq(results[list[1]].text, nil)
  test.ok(results[list[2]].status ~= "broken", "a - -b with the default style")
  local spaced = assert(format.files({ list[2] }, (style.resolve({ space_around_math_operator = false }))))
  test.eq(spaced[list[2]].status, "broken", "a --b would be a comment")
  fs.remove(dir, { recursive = true })
end)

test("a file Lua 5.1 does not compile is left alone, even when the formatter accepts it: parse", function()
  -- EmmyLuaCodeStyle formats an unclosed string by dropping what follows it.
  local dir, list = files({ ["a.lua"] = 'local s = "x\nlocal  t=s"\n', ["b.lua"] = "goto x\n::x::\n" })
  local results = assert(format.files(list, DEFAULT))
  test.eq(results[list[1]], { status = "parse", original = 'local s = "x\nlocal  t=s"\n' })
  test.eq(results[list[2]].status, "parse", "Lua 5.2's goto")
  fs.remove(dir, { recursive = true })
end)

test("a shebang stays; a file that cannot be read is unreadable, the others are formatted", function()
  local dir, list = files({ ["a.lua"] = "#!/usr/bin/env luna\nlocal x=1\nprint(x)\n" })
  list[#list + 1] = dir .. "/missing.lua"
  local results = assert(format.files(list, DEFAULT))
  test.eq(results[list[1]].text, "#!/usr/bin/env luna\nlocal x = 1\nprint(x)\n")
  test.eq(results[list[2]].status, "unreadable")
  test.ok(results[list[2]].message)
  fs.remove(dir, { recursive = true })
end)

test("collect: Lua files of directories, build/ and deps/ at the top and hidden ones skipped; a missing path is refused",
  function()
    local dir, _ = files({})
    for _, name in ipairs({ "a.lua", "b.txt", "build/x.lua", "deps/y.lua", ".h/z.lua", "src/build/w.lua" }) do
      assert(fs.write(dir .. "/" .. name, "", { parents = true }))
    end
    local found = assert(format.collect({ dir }, dir, { "/a.lua" }))
    test.eq(found, { fs.absolute(dir .. "/src/build/w.lua") })
    local ok, err = format.collect({ dir .. "/missing" })
    test.eq(ok, nil)
    test.ok(err:find("missing", 1, true), err)
    fs.remove(dir, { recursive = true })
  end)
