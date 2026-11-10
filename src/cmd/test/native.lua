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
-- cache, named after the process and a random number: it is removed when
-- the run ends and when the build of one fails. If the run was killed, a
-- later run removes what is old: a directory that has not been touched for a
-- day (a run touches its own with each program it builds). A process id says
-- nothing about another process namespace or a reused number, so no id is
-- looked up.
local STALE = 86400
local directory, made = nil, 0
local function programs()
  if not directory then
    local base = assert(require("luna.cmd.build.runtime").cache_dir()) .. "/test"
    assert(fs.mkdir(base, { parents = true }))
    local now = require("@std.time").now()
    for _, name in ipairs(fs.list(base) or {}) do
      local info = name:match("^bin%-%d+") and fs.lstat(base .. "/" .. name)
      if info and info.type == "dir" and now - info.mtime > STALE then
        fs.remove(base .. "/" .. name, { recursive = true })
      end
    end
    directory = ("%s/bin-%d-%s"):format(base, internal.pid(), require("@std.encoding").hex.encode(
      require("@std.random").bytes(6)))
  end
  assert(fs.mkdir(directory, { parents = true }))
  assert(fs.touch(directory))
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
function native.build(file, generated, flags)
  local path = fs.realpath(file)
  if not path then return nil end
  local dir = path:match("^(.*)/[^/]*$")
  dir = dir == "" and "/" or dir
  local root = internal.find_root(dir) or dir
  if not generated or not generated.natives or #generated.natives == 0 then return nil end
  generated = generated or {}
  -- The modules a test sees (luna.cmd.test.child): next to the file, in its
  -- lib/, and next to the project's entry.
  local templates = { dir .. "/?.lua", dir .. "/lib/?.lua" }
  local settings = internal.find_root(dir) and require("luna.cmd.lib.config").load(root)
  if settings and settings.build.entry then
    local entry_dir = (root .. "/" .. settings.build.entry):match("^(.*)/[^/]*$")
    templates[#templates + 1] = entry_dir .. "/?.lua"
    templates[#templates + 1] = entry_dir .. "/lib/?.lua"
  end
  for _, template in ipairs(require("luna.cmd.deps.project").templates(root)) do templates[#templates + 1] = template end
  local modules, natives = {}, {}
  for _, module in ipairs(generated.modules or {}) do modules[module.name] = module.file end
  for _, item in ipairs(generated.natives or {}) do natives[item.name] = item end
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
    permissions = flags,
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
