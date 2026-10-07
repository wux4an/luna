-- `luna run` (docs/specs/run-watch.md, project.md): the command. `luna run
-- <file> [args]` never gets here: main.c runs the script directly, without
-- loading the command line. This handles the rest: the flags, the
-- project's entry (`luna run`, `luna run -- args`) and --watch.
local cli = require("@std.cli")
local config = require("luna.cmd.lib.config")
local native = require("luna.cmd.native")
local ui = require("luna.cmd.lib.ui")

-- The project's entry, or a user error.
local function project_entry()
    local root = config.find(".")
    if not root then
        ui.fail("run", "no script and no Luna.toml in this directory or above: "
            .. "pass a file (luna run app.lua) or create a project (luna init)")
    end
    local project, err = config.load(root)
    if not project then
        ui.fail("run", err)
    end
    return root .. "/" .. project.build.entry
end

-- The flags come before the file, and what follows the file is the
-- program's (it may look like flags): the command takes its arguments as
-- given and reads its own flags here.
return cli.command("run [file] [args]...", "Run a Lua script, or the project's entry", {
    watch = cli.flag("--watch", "restart it when a file it loaded (or Luna.toml) changes"),
    clear = cli.flag("--clear", "with --watch, clear the screen before each run"),
}, function(ctx)
    local rest, i = ctx.rest, 1
    local watch, clear = false, false
    while rest[i] and rest[i]:sub(1, 1) == "-" and rest[i] ~= "-" do
        local flag = rest[i]
        if flag == "--" then
            i = i + 1
            break
        elseif flag == "--watch" then
            watch = true
        elseif flag == "--clear" then
            clear = true
        elseif flag == "-h" or flag == "--help" then
            ctx:write(ctx:help())
            return 0
        else
            ctx:usage_error("unknown flag %s", flag)
        end
        i = i + 1
    end
    if clear and not watch then
        ctx:usage_error("--clear needs --watch")
    end
    -- After the flags: the file, unless `--` said that there is none.
    local file
    if rest[i - 1] ~= "--" and rest[i] ~= nil then
        file = rest[i]
        i = i + 1
    end
    local args = {}
    for j = i, #rest do args[#args + 1] = rest[j] end
    if watch then
        require("luna.cmd.run.watch")({file = file, args = args, clear = clear})
        return 0
    end
    local argv = {file or project_entry()}
    for _, value in ipairs(args) do argv[#argv + 1] = value end
    return native.run_script(argv)
end):passthrough()
    :arg("file", "the script (default: the project's entry)")
    :arg("args", "the script's arguments (in `arg` and `...`)")
    :example("luna run app.lua --port 8080", "a script and its arguments")
    :example("luna run --watch", "the project's entry, restarted on changes")
