-- The compilation units of LuaLS (internals/specs/luals.md): the source list of
-- its build tool (luamake: make.lua, make/code_format.lua and bee.lua's
-- compile/*.lua) written out once. The luna path's twin of `units` in
-- scripts/xmake/luals.lua (`luna task parity` compares the two).

local luals_units = {}

luals_units.VERSION = "3.19.2"

-- bee.lua keeps one file per OS family (`_win.cpp`, `/osx/`): the
-- families each OS compiles, as luamake's `need` lists them.
local FAMILIES = {
  linux = { linux = true, posix = true },
  darwin = { osx = true, posix = true },
  windows = { win = true },
  freebsd = { bsd = true, posix = true },
  openbsd = { bsd = true, posix = true },
  netbsd = { bsd = true, posix = true },
}
local ALL_FAMILIES = { "win", "posix", "osx", "linux", "bsd" }

---The OS part of a triple ("x86_64-unknown-linux-musl" -> "linux").
---@param triple string
---@return string? os
function luals_units.os_of(triple)
  for _, name in ipairs({ "linux", "windows", "darwin", "freebsd", "openbsd", "netbsd" }) do
    if triple:find(name, 1, true) then return name end
  end
end

---@param os_name string
---@param glob fun(pattern: string): string[] paths relative to `root`
local function bee_sources(os_name, glob)
  local keep = FAMILIES[os_name]
  local list = {}
  for _, rel in ipairs(glob("3rd/bee.lua/bee/**/*.cpp")) do
    local skip = false
    for _, family in ipairs(ALL_FAMILIES) do
      if not keep[family] and (rel:find("_" .. family .. "%.cpp$") or rel:find("/bee/" .. family .. "/", 1, true)) then
        skip = true
      end
    end
    -- (macOS: FSEvents needs frameworks luna's bundle does not have: src/luals/macos/filewatch_stub.cpp replaces it)
    if os_name == "darwin" and (rel:find("filewatch_osx.cpp", 1, true) or rel:find("/bee/version.cpp", 1, true)) then
      skip = true
    end
    -- luamake leaves out the crash handler on Linux.
    if os_name == "linux" and rel:find("/bee/crash/linux/", 1, true) then skip = true end
    if not skip then list[#list + 1] = rel end
  end
  return list
end

---Every compilation unit, with paths relative to the LuaLS source tree:
---`{lang = "c"|"c++", source, flags}`.
---@param os_name string
---@param glob fun(pattern: string): string[] paths relative to the tree, sorted by the caller
---@return {lang: string, source: string, flags: string[]}[]
function luals_units.units(os_name, glob)
  -- (Windows: Lua 5.5's luaconf.h picks its own settings from _WIN32)
  local lua_os = os_name == "darwin" and "LUA_USE_MACOSX" or os_name == "windows" and "LUNA_WINDOWS" or "LUA_USE_LINUX"
  local bee = "3rd/bee.lua"
  local lua55 = bee .. "/3rd/lua55"
  local list = {}
  local function add(lang, sources, flags)
    for _, source in ipairs(sources) do list[#list + 1] = { lang = lang, source = source, flags = flags } end
  end
  local function rel(pattern)
    local out = glob(pattern)
    table.sort(out)
    return out
  end
  add("c", { lua55 .. "/onelua.c" }, { "-DMAKE_LIB", "-D" .. lua_os, "-I" .. lua55 })
  add("c", rel("3rd/lpeglabel/*.c"), { "-DMAXRECLEVEL=1000", "-I" .. lua55 })
  add("c++", { bee .. "/3rd/lua-seri/lua-seri.cpp" }, { "-I" .. lua55 })
  add("c++", { bee .. "/3rd/fmt/format.cc" }, { "-I" .. bee .. "/3rd" })
  local bee_list = bee_sources(os_name, glob)
  table.sort(bee_list)
  -- (the crash handler's stack trace asks DbgEng for its interfaces by GUID: INITGUID defines them in that object)
  local plain = {}
  for _, source in ipairs(bee_list) do
    if source:find("stacktrace_win.cpp", 1, true) then
      add("c++", { source }, { "-DINITGUID", "-I" .. bee, "-I" .. lua55 })
    else
      plain[#plain + 1] = source
    end
  end
  add("c++", plain, { "-I" .. bee, "-I" .. lua55 })
  if os_name == "darwin" then
    -- (the two files of bee.lua that need frameworks or the Objective-C runtime: see the stand-ins' comments)
    add("c++", { "@luna/src/luals/macos/filewatch_stub.cpp", "@luna/src/luals/macos/version_stub.cpp" },
      { "-I" .. bee, "-I" .. lua55 })
  end
  add("c++", rel(bee .. "/binding/*.cpp"), { "-DBEE_STATIC", "-I" .. bee, "-I" .. lua55 })
  -- (Windows: the `bee.windows` module, which LuaLS's encoder requires)
  if os_name == "windows" then
    add("c++", { bee .. "/binding/port/lua_windows.cpp" }, { "-DBEE_STATIC", "-I" .. bee, "-I" .. lua55 })
  end
  add("c", { bee .. "/3rd/lua-patch/bee_newstate.c" }, { "-DBEE_STATIC", "-I" .. bee, "-I" .. lua55 })
  -- (Windows: Lua's fopen, getenv, system... take and give UTF-8: bee_utf8_prefix.h renames them, this defines them)
  if os_name == "windows" then add("c++", { bee .. "/3rd/lua-patch/bee_utf8_crt.cpp" }, { "-I" .. bee, "-I" .. lua55 }) end
  add("c++", { bee .. "/bootstrap/main.cpp", bee .. "/bootstrap/bootstrap_init.cpp" },
    { "-D" .. lua_os, "-I" .. bee, "-I" .. lua55 })
  -- EmmyLuaCodeStyle (code_format) uses dynamic_cast: compiled with RTTI.
  local style = "3rd/EmmyLuaCodeStyle"
  local style_sources = {}
  for _, group in ipairs({
    rel(style .. "/CodeFormatLib/src/*.cpp"),
    rel(style .. "/LuaParser/src/**/*.cpp"),
    { style .. "/Util/src/StringUtil.cpp", style .. "/Util/src/Utf8.cpp" },
    rel(style .. "/Util/src/SymSpell/*.cpp"),
    rel(style .. "/Util/src/InfoTree/*.cpp"),
    rel(style .. "/CodeFormatCore/src/**/*.cpp"),
  }) do
    for _, source in ipairs(group) do style_sources[#style_sources + 1] = source end
  end
  add("c++", style_sources, { "-frtti", "-I" .. style .. "/Util/include", "-I" .. style .. "/CodeFormatCore/include",
    "-I" .. style .. "/LuaParser/include", "-I" .. bee .. "/3rd/lua54", "-I" .. style .. "/3rd/wildcards/include" })
  add("c++", { "make/modules.cpp" }, { "-DCODE_FORMAT", "-I" .. bee, "-I" .. lua55 })
  return list
end

return luals_units
