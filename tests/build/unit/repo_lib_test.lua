-- scripts/lib: the modules luna's own build.lua and tasks share. They run from
-- the repository root.
package.path = "./?.lua;" .. package.path
local test = require("@std.test")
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

-- The per-system rule exists three times (src/cmd/build/runtime.lua for `luna build`, scripts/lib/std_conf.lua for
-- the luna path, scripts/xmake/std_build.lua for xmake): they must agree on every name.
test("the per-system rule is the same in luna build, the luna path and xmake", function()
  local runtime = require("luna.cmd.build.runtime")
  local source = assert(io.open("scripts/xmake/std_build.lua", "rb")):read("*a")
  local chunk = assert(loadstring(source, "@scripts/xmake/std_build.lua"))
  local env = setmetatable({
    path = { filename = function(file) return file:match("([^/]+)$") end },
    raise = error,
  }, { __index = _G })
  setfenv(chunk, env)
  chunk()
  local names = {
    "native.c", "poll_linux.c", "poll_darwin.c", "poll_windows.c", "spawn_posix.c", "x_posix.h", "x_linuxy.c",
    "windows.c", "_posix.c", "a_b_c.c", "sub/dir_darwin.c", "x_win32.c",
  }
  for _, os_name in ipairs({ "linux", "macos", "windows" }) do
    for _, name in ipairs(names) do
      local expected = runtime.std_for_system(name, os_name)
      test.eq(std_conf.for_system(name, os_name), expected, name .. " on " .. os_name .. " (std_conf)")
      test.eq(env.for_system(name, os_name), expected, name .. " on " .. os_name .. " (xmake)")
    end
  end
  -- and the groups of the luna path leave out the other systems' files
  local api = memory({})
  api.glob = function(pattern)
    if pattern ~= "m/*.c" then return {} end
    return { "m/native.c", "m/poll_linux.c", "m/poll_darwin.c", "m/poll_windows.c" }
  end
  local function files(os_name)
    local groups = std_conf.groups("m", api, os_name)
    return groups[1] and groups[1].files or {}
  end
  test.eq(files(), { "m/native.c", "m/poll_linux.c" })
  test.eq(files("macos"), { "m/native.c", "m/poll_darwin.c" })
  test.eq(files("windows"), { "m/native.c", "m/poll_windows.c" })
end)
