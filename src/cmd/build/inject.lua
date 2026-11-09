-- What a build script generated, inside a program that runs here (`luna run`,
-- the files of `luna test`): its Lua modules are found by `require` as the
-- chunk `@build/<name>.lua`, and the directory of its files is where
-- `@std.embed` finds `@build/<path>` (internals/specs/build-script.md).
-- `luna build` puts the same into the binary (luna.cmd.build.resolve).
local fs = require("@std.fs")
local results = require("luna.cmd.build.results")
local t = require("luna.cmd.lib.i18n")

local inject = {}

---The chunkname of a generated module.
---@param name string
---@return string
function inject.chunkname(name)
  return "@build/" .. (name:gsub("%.", "/")) .. ".lua"
end

---Makes the modules of a run's results loadable, and its files known to
---`@std.embed`. Called when the state is made, so threads get them too.
---@param path string the results file of the run
function inject.install(path)
  local run = results.load(path)
  if not run or not run.modules then return end
  for _, module in ipairs(run.modules) do
    local file = module.file
    package.preload[module.name] = function(...)
      local source, err = fs.read(file)
      if not source then error(err, 0) end
      local chunk, load_err = loadstring(source, inject.chunkname(module.name))
      if not chunk then error(load_err, 0) end
      return chunk(...)
    end
  end
  -- A native module is linked into a binary: this process cannot load it
  -- (`luna test` builds a program for the files that need one, not for
  -- benchmarks and doctests).
  for _, native in ipairs(run.natives or {}) do
    package.preload[native.name] = package.preload[native.name] or function()
      error(
        t("the native module {name} of build.lua cannot be loaded here (E1108): benchmarks and doctests cannot load it",
          { name = native.name }), 0)
    end
  end
  debug.getregistry()["luna.build_files"] = run.files
end

return inject
