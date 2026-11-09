-- `luna test` of a project whose build.lua made native modules
-- (internals/specs/build-script.md): they are linked into a program and luna
-- loads no shared objects, so a test file that requires one is built, for the
-- host in debug, into a program that runs it (luna.cmd.test.driver) in place
-- of the `luna test --file` child. The runtime and the objects are cached,
-- only the link is redone.
local fs = require("@std.fs")
local internal = require("luna.internal")

local native = {}

-- The driver's source on disk, in luna's cache (one file per version).
local function driver_file()
  local source = assert(internal.embedded("luna.cmd.test.driver"))
  local cache = assert(require("luna.cmd.build.runtime").cache_dir())
  local dir = cache .. "/test"
  assert(fs.mkdir(dir, { parents = true }))
  local path = ("%s/driver-%s.lua"):format(dir, internal.sha256(source):sub(1, 16))
  if not fs.is_file(path) then
    local temporary = ("%s.%d"):format(path, internal.pid())
    assert(fs.write(temporary, source))
    assert(fs.rename(temporary, path))
  end
  return path
end

-- The programs of this run live in a directory of their own in luna's
-- cache, named after the process: it is removed when the run ends, when the
-- build of one fails and, if the run was killed, by the next run (its process
-- is gone).
local directory, made = nil, 0
local function programs()
  if directory then return directory end
  local base = assert(require("luna.cmd.build.runtime").cache_dir()) .. "/test"
  assert(fs.mkdir(base, { parents = true }))
  for _, name in ipairs(fs.list(base) or {}) do
    local pid = name:match("^bin%-(%d+)$")
    if pid and not fs.exists("/proc/" .. pid) then fs.remove(base .. "/" .. name, { recursive = true }) end
  end
  directory = ("%s/bin-%d"):format(base, internal.pid())
  assert(fs.mkdir(directory, { parents = true }))
  return directory
end

---Removes the programs of this run.
function native.cleanup()
  if directory then fs.remove(directory, { recursive = true }) end
  directory = nil
end

---Builds the program that runs a test file, if the file needs one. The
---requires of the file are the ones found when it is built (literal
---`require`s, as `luna build` finds them): a `package.path` it changes or a
---name it computes is not followed.
---@param file string the test file, as luna test names it
---@param generated table the results of build.lua
---@return table? program `{path, files}`: the executable and the files it holds (for --watch)
function native.build(file, generated)
  if not generated.natives or #generated.natives == 0 then return nil end
  local path = fs.realpath(file)
  if not path then return nil end
  local dir = path:match("^(.*)/[^/]*$")
  dir = dir == "" and "/" or dir
  local root = internal.find_root(dir) or dir
  -- The modules a test sees (luna.cmd.test.child): next to the file, in its
  -- lib/, and next to the project's entry.
  local templates = { dir .. "/?.lua", dir .. "/lib/?.lua" }
  local settings = internal.find_root(dir) and require("luna.cmd.lib.config").load(root)
  if settings and settings.build.entry then
    local entry_dir = (root .. "/" .. settings.build.entry):match("^(.*)/[^/]*$")
    templates[#templates + 1] = entry_dir .. "/?.lua"
    templates[#templates + 1] = entry_dir .. "/lib/?.lua"
  end
  local modules, natives = {}, {}
  for _, module in ipairs(generated.modules or {}) do modules[module.name] = module.file end
  for _, item in ipairs(generated.natives) do natives[item.name] = item end
  local options = { templates = templates, modules = { ["@test.file"] = path }, root = root }
  local driver = driver_file()
  -- A file that does not resolve (a syntax error, a missing module) is
  -- reported by the ordinary child, as always.
  local program = require("luna.cmd.build.resolve").program(driver, modules, natives, options)
  if not program or #program.build_natives == 0 then return nil end

  made = made + 1
  local executable = ("%s/%d"):format(programs(), made)
  local triple = internal.host_triple()
  -- The pipeline ends the command with its error (os.exit): the programs go first.
  local exit = os.exit
  os.exit = function(...)
    native.cleanup()
    return exit(...)
  end
  local built, err = pcall(require("luna.cmd.build").pipeline, {
    entry = driver,
    output = executable,
    optimize = "debug",
    targets = { triple },
    quiet = true,
    lint = false,
    scripts = { [triple] = generated },
    resolve = options,
  })
  os.exit = exit
  if not built then
    native.cleanup()
    error(err, 0)
  end
  local files = { path }
  for _, module in ipairs(program.modules) do
    if module.path then files[#files + 1] = fs.absolute(module.path) or module.path end
  end
  return { path = executable, files = files }
end

return native
