-- `luna run` of a project whose build.lua made native modules
-- (internals/specs/build-script.md): they are linked into a program, so the
-- project is built for the host in debug, in luna's cache (the runtime and
-- the objects are cached, only the link is redone), and that program runs
-- with the arguments.
local process = require("@std.process")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local internal = require("luna.internal")

---@param project table the loaded Luna.toml
---@param generated table the results of build.lua
---@param args string[] the program's arguments
---@param granted table the permission flags of the command
---@return integer status
return function(project, generated, args, granted)
  local runner = generated.results:match("^(.*)/[^/]*$") .. "/runner"
  local triple = internal.host_triple()
  require("luna.cmd.build").pipeline({
    output = runner,
    optimize = "debug",
    targets = { triple },
    quiet = true,
    lint = false,
    scripts = { [triple] = generated },
    permissions = granted,
  })
  io.stdout:flush()
  local child, err = process.spawn({ runner, unpack(args) },
    { stdin = "inherit", stdout = "inherit", stderr = "inherit" })
  if not child then ui.fail("run", err, "E0002") end
  local result = child:wait()
  if not result then return 1 end
  return result.code or (128 + (result.signal_number or 1))
end
