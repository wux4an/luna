-- `luna run` of a project whose build.lua made native modules
-- (internals/specs/build-script.md): they are linked into a program, so the
-- project is built for the host in debug, in luna's cache (the runtime and
-- the objects are cached, only the link is redone), and that program runs
-- with the arguments.
local process = require("@std.process")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local internal = require("luna.internal")

---@param project table? the loaded Luna.toml (nil for a file outside a project)
---@param generated table? the results of build.lua (nil when a file was given)
---@param args string[] the program's arguments
---@param granted table the permission flags of the command
---@param opts? {entry?: string, root?: string, offline?: boolean} `entry`: a file given, else the project's entry
---@return integer status
return function(project, generated, args, granted, opts)
  opts = opts or {}
  local triple = internal.host_triple()
  local runner
  if generated then
    runner = generated.results:match("^(.*)/[^/]*$") .. "/runner"
  else
    -- (no build.lua results: the program lives in luna's cache, one per project)
    local fs = require("@std.fs")
    local dir = ("%s/run/%s"):format(assert(require("luna.cmd.build.runtime").cache_dir()),
      internal.sha256((opts.root or "") .. "\0" .. (opts.entry or "")):sub(1, 24))
    assert(fs.mkdir(dir, { parents = true }))
    runner = dir .. "/runner"
  end
  require("luna.cmd.build").pipeline({
    entry = opts.entry,
    output = runner,
    optimize = "debug",
    targets = { triple },
    quiet = true,
    lint = false,
    scripts = { [triple] = generated or {} },
    permissions = granted,
    offline = opts.offline,
  })
  io.stdout:flush()
  local child, err = process.spawn({ runner, unpack(args) },
    { stdin = "inherit", stdout = "inherit", stderr = "inherit" })
  if not child then ui.fail("run", err, "E0002") end
  local result = child:wait()
  if not result then return 1 end
  return result.code or (128 + (result.signal_number or 1))
end
