-- `luna run` (internals/specs/run-watch.md, project.md): the command. `luna run
-- <file> [args]` never gets here: main.c runs the script directly, without
-- loading the command line. This handles the rest: the flags, the
-- project's entry (`luna run`, `luna run -- args`) and --watch.
local cli = require("@std.cli")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local native = require("luna.cmd.native")

-- The project's entry, or a user error.
local function project_entry()
  local root = config.find(".")
  if not root then
    ui.fail("run", t("no script and no Luna.toml in this directory or above: "
      .. "pass a file (luna run app.lua) or create a project (luna init)"), "E0607")
  end
  local project, err, code = config.load(root)
  if not project then
    ui.fail("run", err, code)
  end
  if not project.build.entry then
    ui.fail("run", t("this project has no Lua entry ([build] entry = false)"), "E1110")
  end
  return root .. "/" .. project.build.entry, project
end

-- The flags come before the file, and what follows the file is the
-- program's (it may look like flags): the command takes its arguments as
-- given and reads its own flags here.
local flags = {
  watch = cli.flag("--watch", t("restart it when a file it loaded (or Luna.toml) changes")),
  clear = cli.flag("--clear", t("with --watch, clear the screen before each run")),
  no_lint = cli.flag("--no-lint", t("when the program fails, do not ask the linter about the error")),
  offline = cli.flag("--offline", t("never use the network (an error for what must be fetched)")),
}
-- build.lua's permissions (internals/specs/build-script.md): given before the file.
local permissions = require("luna.cmd.build.permissions")
for name, flag in pairs(permissions.flags()) do flags[name] = flag end

return cli.command("run [file] [args]...", t("Run a Lua script, or the project's entry"), flags, function(ctx)
    local rest, i = ctx.rest, 1
    local watch, clear, lint, offline = false, false, true, false
    local granted, granted_words = {}, {}
    while rest[i] and rest[i]:sub(1, 1) == "-" and rest[i] ~= "-" do
      local flag = rest[i]
      if flag == "--" then
        i = i + 1
        break
      elseif flag == "--watch" then
        watch = true
      elseif flag == "--clear" then
        clear = true
      elseif flag == "--no-lint" then
        lint = false
      elseif flag == "--offline" then
        offline = true
      elseif flag == "-h" or flag == "--help" then
        ctx:write(ctx:help())
        return 0
      elseif permissions.parse_word(flag) then
        local field, value = permissions.parse_word(flag)
        if type(value) == "string" then
          granted[field] = granted[field] or {}
          table.insert(granted[field], value)
        else
          granted[field] = value
        end
        granted_words[#granted_words + 1] = flag
      else
        ctx:usage_error({ kind = "unknown_flag" }, t("unknown flag {flag}", { flag = flag }))
      end
      i = i + 1
    end
    if clear and not watch then
      ctx:usage_error({ kind = "conflict" }, t("--clear needs --watch"))
    end
    -- After the flags: the file, unless `--` said that there is none.
    local file
    if rest[i - 1] ~= "--" and rest[i] ~= nil then
      file = rest[i]
      i = i + 1
    end
    local args = {}
    for j = i, #rest do args[#args + 1] = rest[j] end
    -- `luna run -` is `luna -`: the program on standard input (main.c takes it on the fast path when it can).
    if file == "-" then
      if watch then
        ctx:usage_error({ kind = "conflict" }, t("--watch cannot watch standard input"))
      end
      return require("luna.cmd.inline").run({ "-", unpack(args) })
    end
    if watch then
      require("luna.cmd.run.watch")({
        file = file, args = args, clear = clear, lint = lint, permission_words = granted_words })
      return 0
    end
    -- The project's entry: build.lua first, for the host in debug
    -- (internals/specs/build-script.md); a file given never runs it.
    local entry, project
    if not file then entry, project = project_entry() end
    -- Locked dependencies (internals/specs/dependencies.md): .luna/deps/ made to match Luna.lock,
    -- a missing tree fetched, before the program looks for a module.
    local root = project and project.root or config.find((file:match("^(.*)/[^/]*$")) or ".")
    if root then
      local ok, deps_err, deps_code = require("luna.cmd.deps.project").ensure(root,
        { offline = offline })
      if not ok then ui.fail("run", deps_err, deps_code) end
    end
    local generated = project and require("luna.cmd.build.script").run(project, {
      target = { triple = require("luna.internal").host_triple() },
      mode = "debug",
      flags = granted,
    })
    -- Native modules of build.lua are linked into a program, not loaded: this
    -- builds the project for the host and runs that (E1108's other side).
    if generated and generated.natives and #generated.natives > 0 then
      return require("luna.cmd.run.native")(project, generated, args, granted, {
        entry = file,
        root = root,
        offline = offline,
        permissions = granted,
      })
    end
    local argv = { file or entry }
    for _, value in ipairs(args) do argv[#argv + 1] = value end
    return native.run_script(argv, { lint = lint, build = generated and generated.results })
  end):passthrough()
  :arg("file", t("the script, or - for a program on standard input (default: the project's entry)"))
  :arg("args", t("the script's arguments (in `arg` and `...`)"))
  :example("luna run app.lua --port 8080", t("a script and its arguments"))
  :example("echo 'print(1)' | luna run -", t("a program on standard input, as luna -"))
  :example("luna run --watch", t("the project's entry, restarted on changes"))
