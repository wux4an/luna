-- luna task parity: the xmake path and the luna path agree (internals/specs/repo-build.md,
-- Parity). Run it after `xmake` (which leaves compile_commands.json, build/gen/ and
-- lib/): then
--   1. the translation units: build/luna-units.txt (written by build.lua) against the
--      ones in xmake's compile_commands.json: file, defines, include paths, extra flags;
--   2. the embedded table of Lua and the build info header, generated here, against xmake's;
--   3. the installed trees (lib/luna/runtime, std, doc): `luna build -o build/parity`
--      against the root's, file by file;
--   4. the quick tests with the luna of each path.
-- Byte-equality of the two luna binaries is a goal, not a gate.
package.path = "./?.lua;" .. package.path
local build_info = require("scripts.lib.build_info")
local embed_lua = require("scripts.lib.embed_lua")
local fs = require("@std.fs")
local json = require("@std.json")
local run = require("scripts.lib.run")
local stamp = require("scripts.lib.stamp")

local root = run.root()
local failures = 0
local function report(ok, what, detail)
  print((ok and "  ok    " or "  FAIL  ") .. what)
  if not ok then
    failures = failures + 1
    if detail then print("        " .. detail:gsub("\n", "\n        ")) end
  end
end

local function lines_of(text)
  local set = {}
  for line in text:gmatch("[^\n]+") do set[line] = true end
  return set
end

local function difference(a, b, limit)
  local out = {}
  for line in pairs(a) do
    if not b[line] then out[#out + 1] = line end
  end
  table.sort(out)
  while #out > (limit or 8) do out[#out] = nil end
  return table.concat(out, "\n")
end

local parity = root .. "/build/parity"
assert(fs.remove(parity, { recursive = true }))
run.must({ run.luna(), "build", "-q", "-o", parity }, { env = { LUNA_CACHE_DIR = root .. "/build/parity-cache" } })

-- 1. units ------------------------------------------------------------------------------------
local function xmake_units()
  local commands = assert(json.decode(assert(fs.read("compile_commands.json"))))
  local set = {}
  for _, entry in ipairs(commands) do
    local args = entry.arguments or {}
    local file = entry.file:gsub("^" .. root:gsub("%p", "%%%0") .. "/", "")
    if not file:find("^build/") and not file:find("^deps/luals") then
      local defines, includes, flags = {}, {}, {}
      local i = 2
      while i <= #args - 1 do
        local a = args[i]
        if a == "-o" then
          i = i + 1
        elseif a == "-c" or a == "-Qunused-arguments" or a == "-fvisibility=hidden" or a == "-O3" or a == "-std=gnu11" then
          -- what every unit has
        elseif a:sub(1, 2) == "-D" then
          defines[#defines + 1] = a:sub(3)
        elseif a:sub(1, 2) == "-I" then
          includes[#includes + 1] = (a:sub(3):gsub("^" .. root:gsub("%p", "%%%0") .. "/", ""))
        else
          flags[#flags + 1] = a
        end
        i = i + 1
      end
      table.sort(defines)
      table.sort(includes)
      table.sort(flags)
      set[("%s|%s|%s|%s"):format(file, table.concat(defines, " "), table.concat(includes, " "), table.concat(flags, " "))] =
        true
    end
  end
  return set
end

print("units")
if fs.is_file("compile_commands.json") and fs.is_file(parity .. "/build/luna-units.txt") then
  local theirs, ours = xmake_units(), lines_of(assert(fs.read(parity .. "/build/luna-units.txt")))
  -- (the embedded table is compared apart, below)
  for line in pairs(ours) do
    if line:find("^<generated>") then ours[line] = nil end
  end
  local only_xmake, only_luna = difference(theirs, ours), difference(ours, theirs)
  report(only_xmake == "" and only_luna == "", "the translation units are the same",
    ("only in xmake:\n%s\nonly in build.lua:\n%s"):format(only_xmake, only_luna))
else
  report(false, "compile_commands.json (xmake) and build/luna-units.txt (luna build) are both needed")
end

-- 2. the embedded table -----------------------------------------------------------------------
print("embedded table")
local api = { read = fs.read, is_file = fs.is_file, is_dir = fs.is_dir, glob = fs.glob }
local ours = embed_lua.generate(embed_lua.modules(root, api))
report(fs.read("build/gen/embedded_lua.c") == ours, "embedded_lua.c is the one xmake generated")

-- the header of what the build knows (build/gen/luna_build.h): the same text from the same code
print("build info")
local info = build_info.collect(".", { read = fs.read }, stamp.host_bundle() and stamp.host_bundle():match("[^/]+$"))
report(info ~= nil and fs.read("build/gen/luna_build.h") == build_info.header(info),
  "luna_build.h is the one xmake generated")

-- 3. the installed trees ----------------------------------------------------------------------
print("installed trees")
local function tree(base)
  local sums = {}
  if fs.is_dir(base) then
    for entry in fs.walk(base) do
      if entry.type == "file" then sums[entry.path:sub(#base + 2)] = assert(stamp.sha256_file(entry.path)) end
    end
  end
  return sums
end
for _, name in ipairs({ "runtime", "std", "doc", "tools" }) do
  local ours_tree, theirs_tree = tree(parity .. "/lib/luna/" .. name), tree(root .. "/lib/luna/" .. name)
  -- (LuaLS's executable is compiled by each path with its own flags)
  ours_tree["luals/bin/lua-language-server"], theirs_tree["luals/bin/lua-language-server"] = nil, nil
  -- (what LuaLS wrote when it ran in the tree xmake installed)
  theirs_tree["luals/log/middleScript.lua"], theirs_tree["luals/log/service.log"] = nil, nil
  local differ = {}
  for path, sum in pairs(ours_tree) do
    if theirs_tree[path] ~= sum then differ[#differ + 1] = path end
  end
  for path in pairs(theirs_tree) do
    if not ours_tree[path] then differ[#differ + 1] = path end
  end
  table.sort(differ)
  if name == "tools" and next(ours_tree) == nil then
    print("  skip  lib/luna/tools: LuaLS is not part of this build")
  else
    report(#differ == 0, "lib/luna/" .. name .. " has the same files",
      table.concat(differ, "\n", 1, math.min(#differ, 8)))
  end
end
-- (named luna, one directory below build/: the prefix is found above it, and no lib/ is beside it)
local luna_path = root .. "/build/luna-parity/luna"
assert(fs.remove(root .. "/build/luna-parity", { recursive = true }))
assert(fs.mkdir(root .. "/build/luna-parity"))
assert(fs.rename(parity .. "/luna", luna_path))

-- 4. behavior ---------------------------------------------------------------------------------
print("behavior: the quick tests with each luna")
for _, binary in ipairs({ { "the xmake luna", run.luna() }, { "the luna-built luna", luna_path } }) do
  local ok = run.inherit({ binary[2], "run", "tests/run.lua", "quick" }, { env = { LUNA = binary[2] } })
  report(ok, "quick passes with " .. binary[1])
end

if failures > 0 then run.die(failures .. " parity check(s) failed") end
print("parity: the two paths agree")
