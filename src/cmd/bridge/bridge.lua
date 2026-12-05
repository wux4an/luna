-- `luna bridge` (internals/specs/luna-bridge.md): symbiosis with engines that embed Lua. A group of
-- commands: init, serve, add and bundle.
local cli = require("@std.cli")
local t = require("luna.cmd.lib.i18n")

local group = cli.group("bridge", t("Run luna beside an engine that embeds Lua"))

group:add(
  cli.command("init [dir]", t("Write the SDK into an engine's project"), {},
    function(ctx) return require("luna.cmd.bridge.scaffold").run(ctx) end)
  :arg("dir", t("the engine's project (default: the current directory)"))
  :example("luna bridge init game", t("the SDK, [bridge] and bridge/ in game/")),
  cli.command("serve", t("Run the host for the project in the current directory"), {
    dev = cli.flag("--dev", t("reload the luna-side modules when they change, and log every call")),
    detach = cli.flag("--detach", t("run in the background (the log is in the host's directory)")),
  }, function(ctx) return require("luna.cmd.bridge.serve").run(ctx.flags) end),
  cli.command("add <names>...", t("Add luna-side libraries to the bridge's project (luna add)"), {
    offline = cli.flag("--offline", t("never use the network (an error for what must be fetched)")),
  }, function(ctx) return require("luna.cmd.bridge.serve").add(ctx.args.names, ctx.flags.offline) end)
  :arg("names", t("the dependencies, as luna add takes them")),
  cli.command("bundle", t("Build a luna binary that holds only what the bridge uses"), {
    target = cli.strings("-t, --target", t("the target, repeatable (linux/amd64, linux/arm64, linux/rv64)"),
      { placeholder = "os/arch" }),
  }, function(ctx) return require("luna.cmd.bridge.bundle").run(ctx.flags.target or {}) end)
)

return group
