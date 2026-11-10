-- scripts/lib: the modules luna's own build.lua and tasks share. They run from
-- the repository root.
package.path = "./?.lua;" .. package.path
local test = require("@std.test")
local fs = require("@std.fs")
local embed_lua = require("scripts.lib.embed_lua")
local std_conf = require("scripts.lib.std_conf")
local luals_units = require("scripts.lib.luals_units")

local function memory(files)
  local api = {}
  function api.read(path) return files[path] end

  function api.is_file(path) return files[path] ~= nil end

  function api.is_dir(path) return files[path] == nil and path == "dir" end

  return api
end

test("embed_lua sorts by name and writes the bytes", function()
  local text = embed_lua.generate({
    { name = "b", source = "AB", chunkname = "@b.lua" },
    { name = "a", source = "", chunkname = "@a.lua" },
  })
  assert(text:find('{"a", "@a.lua", module_1, sizeof(module_1)},', 1, true), text)
  assert(text:find('{"b", "@b.lua", module_2, sizeof(module_2)},', 1, true))
  assert(text:find("    65,66,\n", 1, true))
end)

test("embed_lua gives the table the xmake path made", function()
  local old = fs.read("build/gen/embedded_lua.c")
  if not old then return end -- no xmake build here
  local api = { read = fs.read, is_file = fs.is_file, is_dir = fs.is_dir, glob = fs.glob }
  assert(embed_lua.generate(embed_lua.modules(".", api)) == old)
end)

test("std_conf reads a manifest and refuses a bad one", function()
  local api = memory({ ["m/build.conf"] = "# c\ndefine A=1\ninclude deps\nsource x.c\n", ["m/x.c"] = "" })
  api.is_dir = function(path) return path == "m/deps" end
  local conf = std_conf.read("m", api)
  assert(conf.defines[1] == "A=1" and conf.includes[1] == "deps" and conf.sources[1] == "x.c")
  for text, problem in pairs({
    ["define 1x"] = "invalid define",
    ["include ../x"] = "leaves the module",
    ["source nope.c"] = "no such source",
    ["frob x"] = "unknown directive",
  }) do
    local bad = memory({ ["m/build.conf"] = text .. "\n" })
    local ok, err = pcall(std_conf.read, "m", bad)
    assert(not ok and err:find(problem, 1, true), text)
  end
  assert(std_conf.read("none", memory({})) == nil)
end)

test("LuaLS's units: a family per OS", function()
  local tree = {
    "3rd/bee.lua/bee/a_posix.cpp", "3rd/bee.lua/bee/b_win.cpp", "3rd/bee.lua/bee/osx/c.cpp",
    "3rd/bee.lua/bee/crash/linux/d.cpp", "3rd/bee.lua/bee/e.cpp",
  }
  local function glob(pattern)
    if pattern == "3rd/bee.lua/bee/**/*.cpp" then return tree end
    return {}
  end
  local function bee(os_name)
    local names = {}
    for _, unit in ipairs(luals_units.units(os_name, glob)) do
      if unit.source:find("/bee/", 1, true) and unit.source:find("^3rd/bee.lua/bee/") then
        names[#names + 1] = unit.source:match("[^/]+$")
      end
    end
    return table.concat(names, " ")
  end
  assert(bee("linux") == "a_posix.cpp e.cpp", bee("linux"))
  assert(bee("windows") == "b_win.cpp d.cpp e.cpp", bee("windows"))
  assert(luals_units.os_of("aarch64-unknown-linux-musl") == "linux")
end)
