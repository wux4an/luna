-- luna's command line (internals/specs/luna-cli.md): an @std.cli app made of the
-- commands in src/cmd/<command>/. main.c runs it for everything but the
-- backend's tools and `luna run <file>`.
-- `luna repl`, and `luna` alone with a terminal on both sides, start the REPL without building the command
-- line (the other commands' modules, about 25 ms): the REPL is what people open to try something, and
-- starts at once. Anything else about it (`luna repl --help`) takes the whole app.
if arg and (arg[1] == "repl" and arg[2] == nil or arg[1] == nil) then
  local tty = require("@std.tty")
  if arg[1] == "repl" or (tty.is_terminal(io.stdin) and tty.is_terminal(io.stdout)) then
    return {
      run = function() return require("luna.cmd.repl.loop").run() end,
    }
  end
end

local cli = require("@std.cli")
local t = require("luna.cmd.lib.i18n")
local native = require("luna.cmd.native")

local app = cli.app("luna", t("A Lua 5.1 runtime and toolchain in one static binary."), {
  version = require("luna.cmd.lib.version").line(native.build),
  i18n = t,
  report = require("luna.cmd.lib.ui").usage,
})

app:add(require("luna.cmd.run"), require("luna.cmd.build"), require("luna.cmd.graph"), require("luna.cmd.test"),
  require("luna.cmd.init"),
  require("luna.cmd.task"), require("luna.cmd.add"), require("luna.cmd.tidy"),
  require("luna.cmd.lint"), require("luna.cmd.fmt"), require("luna.cmd.lsp"), require("luna.cmd.doc"),
  require("luna.cmd.repl"), require("luna.cmd.bridge"))

-- `luna --explain <code|name>` (luna.cmd.explain): luna's own flag, not a
-- command's (inherit = false); handled before @std.cli would ask for a
-- command.
local explain = require("luna.cmd.explain")
app:flags({
  explain = cli.string("--explain", t("explain an error, warning or lint code (E0101, L2050)"),
    { placeholder = "code", inherit = false }),
  tour = cli.flag("--tour", t("serve luna's documentation on localhost: its guides and @std's reference"),
    { inherit = false }),
  llms = cli.flag("--llms", t("print a primer for AI agents: how to use luna and read its docs"), { inherit = false }),
  code = cli.string("-e",
    t("run Lua code from the command line (`luna -` reads it from stdin): luna -e 'print(1 + 1)' [args]"),
    { placeholder = "code", inherit = false }),
})
local run = app.run
function app:run(argv)
  argv = argv or {}
  -- `luna --tour`: also handled before a command is asked for.
  if argv[1] == "--tour" and #argv == 1 then
    require("luna.cmd.tour").run()
    return 0
  end
  -- `luna -e <code> [args]` and `luna - [args]`: code without a file (main.c runs them itself, except
  -- for these cases: no code, a terminal as stdin, a project whose dependencies are to be fetched).
  if argv[1] == "-e" or argv[1] == "-" then return require("luna.cmd.inline").run(argv) end
  -- `luna --llms`: the primer for AI agents (luna.cmd.llms), on stdout.
  if argv[1] == "--llms" and #argv == 1 then return require("luna.cmd.llms").run(io.stdout) end
  local key = argv[1] == "--explain" and argv[2] or (argv[1] or ""):match("^%-%-explain=(.+)$")
  if key and (#argv == (argv[1] == "--explain" and 2 or 1)) then
    return explain(key, io.stdout, io.stderr)
  end
  -- build.lua's permission flags: a bare `--allow-run`, `--allow-env` or
  -- `--allow-read` means all (luna.cmd.build.permissions).
  if argv[1] == "build" or argv[1] == "test" then
    argv = require("luna.cmd.build.permissions").expand(argv, 2)
  end
  return run(self, argv)
end

app:add(cli.command("version", t("Show the version (also -V, --version)"), {
  verbose = cli.flag("--verbose", t("print every field of the build: commit, Lua, LLVM, target")),
}, function(ctx)
  local version = require("luna.cmd.lib.version")
  if ctx.flags.verbose then
    ctx:print("%s", version.verbose(native.build, native.backend_api))
  else
    ctx:print("luna %s", version.line(native.build))
  end
end))

-- The drop-in tools: the backend runs them before the command line starts
-- (src/backend/dispatch.cpp, tools.cpp); they are here for the help and
-- for shell completion.
local TOOLS = {
  { "cc", t("C compiler (full Clang driver)") },
  { "c++", t("C++ compiler") },
  { "ar", t("Create and modify static libraries") },
  { "ranlib", t("Generate the index of a static library") },
  { "objcopy", t("Copy and transform object files") },
  { "strip", t("Remove symbols and debug information") },
  { "nm", t("List the symbols of an object file") },
  { "readelf", t("Display the structure of an ELF file") },
  { "dlltool", t("Make Windows import libraries") },
}
for _, tool in ipairs(TOOLS) do
  app:command(tool[1], tool[2], function(ctx)
    ctx:error(t("{tool} is run by the backend, before the command line", { tool = tool[1] }))
  end):passthrough():section(t("Drop-in tools (same arguments as their LLVM/binutils counterparts)"))
end

-- Every environment variable luna reads (LUNA_TRACE is internal: --watch's).
app:env("LUNA_CACHE_DIR", t("where luna build keeps the compiled runtime and @std objects"))
  :env("XDG_CACHE_HOME", t("the cache's base without LUNA_CACHE_DIR (default: ~/.cache)"))
  :env("NO_COLOR", t("not empty: no colors (no-color.org)"))
  :env("FORCE_COLOR", t("colors even without a terminal (0-3: none, 16, 256, truecolor)"))
  :env("COLORTERM", t("truecolor or 24bit: 16 million colors"))
  :env("TERM", t("the terminal's kind: *-256color gives 256 colors, dumb none"))
  :env("COLORFGBG", t("the background's color, when the terminal does not tell it"))
  :env("COLUMNS", t("the width of the help when it is not a terminal"))
  :env("LUNA_LANG", t("luna's language: en, es, pt, fr, it, ro, ca (default: LANG)"))
  :env("LANG", t("the system's language, unless LC_ALL or LC_MESSAGES are set"))
  :env("LUNA_OFFLINE", t("not empty or 0: no network, only the cache"))

app:epilog(t("The drop-in tools also answer to their own name: with a symlink `cc -> luna`, `cc hello.c` is "
  .. "the same as `luna cc hello.c`."))

-- What the tests record (LUNA_REACH) starts here: the command line above loads every command, and the
-- first argument (arg[1]) says which one runs.
require("luna.internal").reach_reset(arg and arg[1])

return app
