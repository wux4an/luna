-- The world a build script sees (internals/specs/build-script.md): its own
-- `require`, an `@std.fs` that records what the script reads, and the
-- environment its chunks run in. Used by luna.cmd.build.child.
local fs = require("@std.fs")

local sandbox = {}

-- What the script's @std.fs has of the real one: the functions that read
-- (each recorded as an input) and the ones that write.
local READS = { read = "file", lines = "file", exists = "kind", is_file = "kind", is_dir = "kind", list = "list" }
local WRITES = { "write", "mkdir", "remove" }

-- A file system for the script: `record(kind, key)` is told about every
-- read, with the absolute path (or the pattern).
local function new_fs(record)
  local wrapped = {}
  for name, kind in pairs(READS) do
    wrapped[name] = function(path, ...)
      if type(path) == "string" then record(kind, fs.absolute(path)) end
      return fs[name](path, ...)
    end
  end
  wrapped.glob = function(pattern, ...)
    if type(pattern) == "string" then record("glob", pattern) end
    return fs.glob(pattern, ...)
  end
  for _, name in ipairs(WRITES) do wrapped[name] = fs[name] end
  return wrapped
end

---The world of one build script's run.
---@param request table the driver's request (root, script, env…)
---@param record fun(kind: string, key: string) told about every input read
---@param build table the real @std.build, for the script's own chunk
---@return {environment: fun(is_script: boolean): table}
function sandbox.new(request, record, build)
  local self = {}
  local script_dir = (request.root .. "/" .. request.script):match("^(.*)/[^/]*$")
  local wrapped_fs = new_fs(record)
  local loaded = {}

  -- The root-relative chunkname of a file of the project.
  local function chunkname(file)
    return "@" .. (file:sub(1, #request.root + 1) == request.root .. "/" and file:sub(#request.root + 2) or file)
  end

  local make_require

  ---The environment a chunk runs in: the script's own, or a module's.
  ---@param is_script boolean whether it is build.lua itself
  ---@return table
  function self.environment(is_script)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.require = make_require(is_script)
    return env
  end

  function make_require(is_script)
    return function(name)
      if type(name) ~= "string" then error("bad argument #1 to 'require' (string expected)", 2) end
      local std = name:match("^@?std%.(.+)$")
      if std == "build" then
        if is_script then return build end
        error("@std.build exists only in build.lua", 2)
      elseif std == "fs" then
        return wrapped_fs
      elseif std then
        return require("@std." .. std)
      end
      if loaded[name] ~= nil then return loaded[name] end
      local relative = name:gsub("%.", "/")
      local tried = {}
      for _, template in ipairs({ script_dir .. "/?.lua", script_dir .. "/lib/?.lua" }) do
        local file = template:gsub("%?", (relative:gsub("%%", "%%%%")))
        local text = fs.is_file(file) and fs.read(file)
        record("file", file)
        if text then
          local chunk, err = loadstring(text, chunkname(file))
          if not chunk then error(err, 0) end
          setfenv(chunk, self.environment(false))
          loaded[name] = true
          local value = chunk(name)
          if value ~= nil then loaded[name] = value end
          return loaded[name]
        end
        tried[#tried + 1] = "\n\tno file '" .. file .. "'"
      end
      error(("module '%s' not found:%s"):format(name, table.concat(tried)), 2)
    end
  end

  return self
end

return sandbox
