-- `luna repl` (internals/specs/luna-repl.md): the REPL. On a pipe it reads entries line by line and writes
-- results without colours or editing; on a terminal it is the line editor.
local cli = require("@std.cli")
local t = require("luna.cmd.lib.i18n")

return cli.command("repl", t("Start the REPL: Lua you type, with its results shown"), {
  quiet = cli.flag("-q, --quiet", t("no welcome and no goodbye")),
  timeout = cli.number("--timeout", t("stop an entry after this many seconds (default: no limit)"),
    { min = 0, placeholder = "seconds" }),
}, function(ctx)
  return require("luna.cmd.repl.loop").run({ quiet = ctx.flags.quiet, timeout = ctx.flags.timeout })
end)
