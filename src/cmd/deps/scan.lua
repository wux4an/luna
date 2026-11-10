-- The modules a project requires (internals/specs/dependencies.md, `luna tidy`): every Lua
-- file of the project read the way `luna build` reads it (the `require`
-- calls on the bytecode, literal names only). Hidden directories, other
-- projects (a directory with its own Luna.toml: fixtures, vendored
-- packages) and the output directory are skipped.
local fs = require("@std.fs")
local internal = require("luna.internal")

local scan = {}

scan.STDLIB = {
  _G = true,
  coroutine = true,
  debug = true,
  io = true,
  math = true,
  os = true,
  package = true,
  string = true,
  table = true,
}

---The Lua files of a project, relative to its root, sorted.
---@param config table the loaded Luna.toml
---@return string[]
function scan.files(config)
  local root, files = config.root, {}
  local output = config.build.output
  local function walk(dir, relative)
    for _, name in ipairs(fs.list(dir) or {}) do
      local path = dir .. "/" .. name
      local rel = relative == "" and name or (relative .. "/" .. name)
      if name:sub(1, 1) ~= "." then
        local info = fs.stat(path)
        if info and info.type == "dir" then
          if not fs.is_file(path .. "/Luna.toml") and rel ~= output then walk(path, rel) end
        elseif info and info.type == "file" and name:match("%.lua$") then
          files[#files + 1] = rel
        end
      end
    end
  end
  walk(root, "")
  table.sort(files)
  return files
end

-- Does the project itself give the module `name` for a file in `directory`?
local function project_gives(name, config, directory)
  local relative = name:gsub("%.", "/")
  local dirs = { directory, config.root, config.root .. "/" .. config.package.modules }
  if config.build.entry then
    local entry_dir = (config.root .. "/" .. config.build.entry):match("^(.*)/[^/]*$")
    dirs[#dirs + 1] = entry_dir
    dirs[#dirs + 1] = entry_dir .. "/lib"
  end
  dirs[#dirs + 1] = config.root .. "/.luna/build"
  for _, dir in ipairs(dirs) do
    if fs.is_file(dir .. "/" .. relative .. ".lua") or fs.is_file(dir .. "/" .. relative .. "/init.lua") then return true end
  end
  return false
end

---The modules that neither the project, @std nor Lua give, by the files that require them.
---Three results: the modules required with a literal name (`require("x")`); the optional ones
---(`pcall(require, "x")`: the program does not need them, a dependency may still be kept for them); and
---the places of the uses that name no module the scan can read (`require(name)`, `local r = require`,
---`xpcall(require, …)`), as `file:line`.
---@param config table
---@return table<string, string[]> required module -> "file:line" places
---@return table<string, string[]> optional module -> places
---@return string[] dynamic places
function scan.requires(config)
  local found, optional, dynamic = {}, {}, {}
  for _, rel in ipairs(scan.files(config)) do
    local file = config.root .. "/" .. rel
    local text = fs.read(file)
    local compiled = text and internal.compile(text, "@" .. rel)
    if compiled then
      local directory = file:match("^(.*)/[^/]*$")
      local function given(name)
        return scan.STDLIB[name] or name:match("^@std%.") or name:match("^std%.") or name:match("^luna%.")
          or project_gives(name, config, directory)
      end
      for _, required in ipairs(compiled.requires) do
        local name = required.name
        if not given(name) then
          found[name] = found[name] or {}
          table.insert(found[name], ("%s:%d"):format(rel, required.line))
        end
      end
      for _, use in ipairs(compiled.dynamic or {}) do
        local place = ("%s:%d"):format(rel, use.line)
        if use.optional then
          if not given(use.optional) then
            optional[use.optional] = optional[use.optional] or {}
            table.insert(optional[use.optional], place)
          end
        else
          dynamic[#dynamic + 1] = place
        end
      end
    end
  end
  return found, optional, dynamic
end

return scan
