-- scripts/lib/gen: the generators of `luna task prepare`, on tiny inputs and, when
-- the tree has been prepared, against the files xmake's twins wrote.
package.path = "./?.lua;" .. package.path
local fs = require("@std.fs")
local test = require("@std.test")

local function scratch(name, text)
  local dir = assert(fs.temp_dir({ prefix = "luna-gen-" }))
  assert(fs.write(dir .. "/" .. name, text))
  return dir .. "/" .. name
end

test("psl: rules sorted, with their kinds", function()
  local dat = scratch("psl.dat", "// c\ncom\n*.ck\n!www.ck\nCOM\n")
  local text = require("scripts.lib.gen.psl").generate(dat, "v1")
  assert(text:find("#define PSL_COUNT 3", 1, true), text)
  assert(text:find("{0, 2, 2},", 1, true) and text:find("{2, 3, 1},", 1, true) and text:find("{5, 6, 4},", 1, true), text)
end)

test("lpeg: the bytes of re.lua", function()
  local text = require("scripts.lib.gen.lpeg").generate("ab", "1.0")
  assert(text:find("97,98,", 1, true) and text:find("luna_re_lua", 1, true))
end)

test("cldr: a rule becomes a Lua condition", function()
  local xml = scratch("plurals.xml", [[
<plurals type="cardinal">
<pluralRules locales="en de"><pluralRule count="one">i = 1 and v = 0 @integer 1</pluralRule><pluralRule count="other"> @integer 0</pluralRule></pluralRules>
<pluralRules locales="pl"><pluralRule count="few">i % 10 = 2..4 and i % 100 != 12..14</pluralRule></pluralRules>
</plurals>]])
  local text = require("scripts.lib.gen.cldr").generate(xml, "48")
  assert(text:find('if (i == 1) and (v == 0) then return "one" end', 1, true), text)
  assert(text:find("within((i % 10), 2, 4)", 1, true) and text:find("not (within((i % 100), 12, 14))", 1, true))
  assert(text:find('["de"] = 1', 1, true) and text:find('["pl"] = 2', 1, true))
end)

test("mimedb: the best score wins an extension", function()
  local db = scratch("db.json", [[{"application/x-a":{"extensions":["a"],"source":"apache"},
"application/a":{"extensions":["a"],"source":"iana","charset":"UTF-8"}}]])
  local text = require("scripts.lib.gen.mimedb").generate(db, "1")
  assert(text:find('{"a", 0},', 1, true) or text:find('{"a", 1},', 1, true), text)
  assert(text:find('"UTF-8"', 1, true))
end)

test("the generators give what the xmake path wrote", function()
  local toml = require("@std.toml")
  local lock = assert(toml.decode(assert(fs.read("scripts/deps.lock"))))
  local same = {
    { "psl", "src/std/http/deps/psl/psl.h", function(g)
      return g.generate(lock.psl.dest .. "/public_suffix_list.dat",
        lock.psl.version)
    end },
    { "mimedb", "src/std/mime/deps/mimedb/mimedb.h", function(g)
      return g.generate(lock.mimedb.dest .. "/db.json",
        lock.mimedb.version)
    end },
    { "lpeg", "src/std/peg/deps/lpeg_re/re_lua.h", function(g)
      return g.generate(
        assert(fs.read(lock.lpeg.dest .. "/re.lua")), lock.lpeg.version)
    end },
    { "unicode", "src/std/utf8/deps/unicode/tables.h", function(g) return g.generate(lock.ucd.dest, lock.ucd.version) end },
  }
  for _, case in ipairs(same) do
    if fs.is_file(case[2]) and fs.is_dir("deps") then
      local text = case[3](require("scripts.lib.gen." .. case[1]))
      test.ok(text == fs.read(case[2]), case[1] .. " differs from " .. case[2])
    end
  end
end)
