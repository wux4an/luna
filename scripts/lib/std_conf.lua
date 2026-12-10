-- How a native @std module (src/std/<name>/) is compiled: every .c of the module
-- and of its deps/<lib>/ (not under included/), each deps/<lib>/ (and its
-- included/) an include path, and the defines, include paths and sources of an
-- optional build.conf (internals/specs/std-conventions.md). The luna path's
-- twin of scripts/xmake/std_build.lua; `luna task parity` compares the
-- translation units the two make.

local std_conf = {}

local function inside(file)
  if file:sub(1, 1) == "/" then return false end
  local depth = 0
  for part in file:gmatch("[^/]+") do
    if part == ".." then
      depth = depth - 1
      if depth < 0 then return false end
    elseif part ~= "." then
      depth = depth + 1
    end
  end
  return true
end

---A module's build.conf, or nil without one; raises "<file>:<line>: <message>".
---@param dir string
---@param fs {read: fun(path: string): string?, is_file: fun(path: string): boolean, is_dir: fun(path: string): boolean}
---@return {defines: string[], includes: string[], sources: string[]}?
function std_conf.read(dir, fs)
  local file = dir .. "/build.conf"
  local text = fs.read(file)
  if not text then return nil end
  local result = { defines = {}, includes = {}, sources = {} }
  local number = 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    number = number + 1
    local function fail(message) error(("%s:%d: %s"):format(file, number, message), 0) end
    line = line:match("^%s*(.-)%s*$")
    if line ~= "" and line:sub(1, 1) ~= "#" then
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
      elseif directive == "source" and not fs.is_file(dir .. "/" .. rest) then
        fail("no such source: " .. rest)
      elseif directive == "include" and not fs.is_dir(dir .. "/" .. rest) then
        fail("no such directory: " .. rest)
      end
      result[list][#result[list] + 1] = rest
    end
  end
  return result
end

-- The per-system rule (internals/specs/native-per-os.md): a module's own file `<part>_<system>.c` (system: linux,
-- darwin, windows, posix = linux and darwin) is compiled only for that system's targets; any other file compiles
-- everywhere. src/cmd/build/runtime.lua (std_for_system) and scripts/xmake/std_build.lua apply the same rule.
local SYSTEM_FILES = {
  linux = { linux = true, posix = true },
  macos = { darwin = true, posix = true },
  windows = { windows = true },
}

---Whether a module's own file (a name or a path) is compiled for a target's system (linux, macos, windows).
---@param file string
---@param os_name string?
---@return boolean
function std_conf.for_system(file, os_name)
  local suffix = file:match("([^/]+)$"):match("^.+_(%l+)%.c$")
  if not os_name or (suffix ~= "linux" and suffix ~= "darwin" and suffix ~= "windows" and suffix ~= "posix") then
    return true
  end
  local allowed = SYSTEM_FILES[os_name]
  return allowed ~= nil and allowed[suffix] == true
end

---The groups of C files of a module, each with its includes, defines and flags.
---@param dir string src/std/<name> (relative to the root)
---@param fs {read: fun(path: string): string?, is_file: fun(path: string): boolean, is_dir: fun(path: string): boolean, glob: fun(pattern: string): string[]}
---@param os_name string? the target's system: linux (the default), macos or windows
---@return {files: string[], includes: string[], defines: string[], flags: string[]}[]
function std_conf.groups(dir, fs, os_name)
  os_name = os_name or "linux"
  local manifest = std_conf.read(dir, fs)
  local libs = {}
  for _, lib in ipairs(fs.glob(dir .. "/deps/*")) do
    if fs.is_dir(lib) then libs[#libs + 1] = lib end
  end
  table.sort(libs)
  local includes = {}
  for _, lib in ipairs(libs) do
    includes[#includes + 1] = lib
    if fs.is_dir(lib .. "/included") then includes[#includes + 1] = lib .. "/included" end
  end
  local defines = {}
  if manifest then
    for _, include in ipairs(manifest.includes) do includes[#includes + 1] = dir .. "/" .. include end
    defines = manifest.defines
  end
  local own = { files = {}, includes = includes, defines = defines, flags = {} }
  local third = { files = {}, includes = includes, defines = defines, flags = { "-w" } }
  if manifest and #manifest.sources > 0 then
    for _, source in ipairs(manifest.sources) do
      local group = source:sub(1, 5) == "deps/" and third or own
      if group == third or std_conf.for_system(source, os_name) then
        group.files[#group.files + 1] = dir .. "/" .. source
      end
    end
  else
    for _, file in ipairs(fs.glob(dir .. "/*.c")) do
      if std_conf.for_system(file, os_name) then own.files[#own.files + 1] = file end
    end
    for _, lib in ipairs(libs) do
      for _, file in ipairs(fs.glob(lib .. "/**/*.c")) do
        if not file:sub(#lib + 2):match("^included/") then third.files[#third.files + 1] = file end
      end
    end
  end
  table.sort(own.files)
  table.sort(third.files)
  local groups = {}
  if #own.files > 0 then groups[#groups + 1] = own end
  if #third.files > 0 then groups[#groups + 1] = third end
  return groups
end

return std_conf
