-- luna task prepare: fetches the pinned sources of scripts/deps.lock into the tree
-- (deps/, src/std/*/deps/) and generates the tables made from them (Unicode,
-- CLDR's plural rules, mime-db, the Public Suffix List, LPeg's re.lua, tzdata).
-- build.lua never writes the tree: this does, exactly where xmake puts them.
-- Each generated file is rewritten only when its inputs changed (a stamp in
-- build/deps/).
package.path = "./?.lua;" .. package.path
local deps = require("scripts.lib.deps")
local fs = require("@std.fs")
local run = require("scripts.lib.run")
local stamp = require("scripts.lib.stamp")

deps.fetch()

local lock = {}
for _, dep in ipairs(deps.lock()) do lock[dep.name] = dep end

-- Writes `text` unless the file already has it.
local function put(path, text)
  if fs.read(path) == text then return end
  assert(fs.mkdir(path:match("^(.*)/[^/]*$"), { parents = true }))
  assert(fs.write(path, text))
end

-- Runs `make()` -> text for an output when the stamp's key changed.
local function generate(name, output, key, label, make)
  local file = "build/deps/" .. name .. ".lstamp"
  if fs.is_file(output) and (fs.read(file) or ""):gsub("%s+$", "") == key then return end
  print("luna: generating " .. label)
  put(output, make())
  assert(fs.write(file, key .. "\n"))
end

local function code_of(name) return assert(stamp.sha256_file("scripts/lib/gen/" .. name .. ".lua")) end

local ucd, mimedb, psl, lpeg, cldr = lock.ucd, lock.mimedb, lock.psl, lock.lpeg, lock.cldr
generate("unicode", "src/std/utf8/deps/unicode/tables.h", ucd.sha256 .. " " .. code_of("unicode"),
  "the Unicode " .. ucd.version .. " tables", function()
    return require("scripts.lib.gen.unicode").generate(ucd.dest, ucd.version)
  end)
generate("mimedb", "src/std/mime/deps/mimedb/mimedb.h", mimedb.sha256 .. " " .. code_of("mimedb"),
  "the mime-db " .. mimedb.version .. " table", function()
    return require("scripts.lib.gen.mimedb").generate(mimedb.dest .. "/db.json", mimedb.version)
  end)
generate("psl", "src/std/http/deps/psl/psl.h", psl.sha256 .. " " .. code_of("psl"),
  "the Public Suffix List table (" .. psl.version .. ")", function()
    return require("scripts.lib.gen.psl").generate(psl.dest .. "/public_suffix_list.dat", psl.version)
  end)
generate("cldr", "src/std/i18n/internal/plural.lua", cldr.sha256 .. " " .. code_of("cldr"),
  "the CLDR " .. cldr.version .. " plural rules", function()
    return require("scripts.lib.gen.cldr").generate(cldr.dest .. "/plurals.xml", cldr.version)
  end)
generate("lpeg", "src/std/peg/deps/lpeg_re/re_lua.h", lpeg.sha256 .. " " .. code_of("lpeg"),
  "LPeg " .. lpeg.version .. "'s re.lua", function()
    return require("scripts.lib.gen.lpeg").generate(assert(fs.read(lpeg.dest .. "/re.lua")), lpeg.version)
  end)
local tz = lock.tzdata
generate("tzdata", "src/std/datetime/deps/tzdata/tzdata.h",
  lock.tzcode.sha256 .. " " .. tz.sha256 .. " " .. code_of("tzdata"), "the time zones of tzdata " .. tz.version,
  function()
    return require("scripts.lib.gen.tzdata").generate(run.luna(), lock.tzcode.dest, tz.dest, tz.version,
      "build/tzdata-luna")
  end)
