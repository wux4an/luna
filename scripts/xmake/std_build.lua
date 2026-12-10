-- How xmake compiles a native @std module (src/std/<name>/): by default
-- every .c of the module and of its deps/<lib>/ (not under included/),
-- each deps/<lib>/ (and its included/) an include path; an optional
-- build.conf adds defines and include paths and can list the sources
-- (internals/specs/std-conventions.md, "Build manifest"). Parsed as
-- src/cmd/build/runtime.lua's std_build_conf parses it for `luna build`.

local function inside(file)
  if file:startswith("/") then
    return false
  end
  local depth = 0
  for _, part in ipairs(file:split("/", { plain = true })) do
    if part == ".." then
      depth = depth - 1
      if depth < 0 then
        return false
      end
    elseif part ~= "." and part ~= "" then
      depth = depth + 1
    end
  end
  return true
end

-- dir/build.conf -> {defines, includes, sources} | nil (no manifest);
-- raises "<file>:<line>: <message>" on an error.
function conf(dir)
  local file = path.join(dir, "build.conf")
  if not os.isfile(file) then
    return nil
  end
  local result = { defines = {}, includes = {}, sources = {} }
  local number = 0
  for line in (io.readfile(file) .. "\n"):gmatch("([^\n]*)\n") do
    number = number + 1
    local function fail(message)
      raise("%s:%d: %s", path.relative(file, os.projectdir()), number, message)
    end
    line = line:trim()
    if line ~= "" and not line:startswith("#") then
      local directive, rest = line:match("^(%S+)%s*(.*)$")
      local list = ({ define = "defines", include = "includes", source = "sources" })[directive]
      if not list then
        fail(("unknown directive '%s'"):format(directive))
      elseif rest == "" then
        fail(directive .. " needs a value")
      elseif rest:find("%s") then
        fail(directive .. " takes one " .. (directive == "define" and "value" or "path"))
      elseif directive == "define" then
        if not rest:match("^[%a_][%w_]*$") and not rest:match("^[%a_][%w_]*=") then
          fail(("invalid define '%s'"):format(rest))
        end
      elseif not inside(rest) then
        fail("path leaves the module: " .. rest)
      elseif directive == "source" and not os.isfile(path.join(dir, rest)) then
        fail("no such source: " .. rest)
      elseif directive == "include" and not os.isdir(path.join(dir, rest)) then
        fail("no such directory: " .. rest)
      end
      table.insert(result[list], rest)
    end
  end
  return result
end

-- The per-system rule (internals/specs/native-per-os.md): a module's own file `<part>_<system>.c` (system: linux,
-- darwin, windows, posix = linux and darwin) is compiled only for that system's targets; any other file compiles
-- everywhere. src/cmd/build/runtime.lua and scripts/lib/std_conf.lua apply the same rule. os_name is a target's
-- system as `luna build` names it: linux, macos or windows.
local SYSTEM_FILES = {
  linux = { linux = true, posix = true },
  macos = { darwin = true, posix = true },
  windows = { windows = true },
}

function for_system(file, os_name)
  local name = path.filename(file)
  local suffix = name:match("^.+_(%l+)%.c$")
  if suffix ~= "linux" and suffix ~= "darwin" and suffix ~= "windows" and suffix ~= "posix" then
    return true
  end
  local allowed = SYSTEM_FILES[os_name]
  return allowed ~= nil and allowed[suffix] == true
end

-- The system of a target, as `luna build` names it.
function system_of(target)
  if target:is_plat("macosx") then
    return "macos"
  elseif target:is_plat("windows", "mingw") then
    return "windows"
  end
  return "linux"
end

-- Adds the C of the module in dir to target, each file with its include
-- paths and defines; third-party code (under deps/) with -w: it is never
-- changed, so its warnings are not ours to fix (`luna build` compiles
-- everything with -w).
function add(target, dir)
  local manifest = conf(dir)
  local libs = os.dirs(path.join(dir, "deps/*"))
  local includes = {}
  for _, lib in ipairs(libs) do
    table.insert(includes, lib)
    if os.isdir(path.join(lib, "included")) then
      table.insert(includes, path.join(lib, "included"))
    end
  end
  local defines = {}
  if manifest then
    for _, include in ipairs(manifest.includes) do
      table.insert(includes, path.join(dir, include))
    end
    defines = manifest.defines
  end
  local os_name = system_of(target)
  local own = { includedirs = includes, defines = defines }
  local third_party = { includedirs = includes, defines = defines, cflags = "-w" }
  if manifest and #manifest.sources > 0 then
    for _, source in ipairs(manifest.sources) do
      if source:startswith("deps/") then
        target:add("files", path.join(dir, source), third_party)
      elseif for_system(source, os_name) then
        target:add("files", path.join(dir, source), own)
      end
    end
    return
  end
  for _, file in ipairs(os.files(path.join(dir, "*.c"))) do
    if for_system(file, os_name) then
      target:add("files", file, own)
    end
  end
  for _, lib in ipairs(libs) do
    if #os.files(path.join(lib, "**.c")) > 0 then
      target:add("files", path.join(lib, "**.c|included/**.c"), third_party)
    end
  end
end
