-- `luna init [dir] [--name <name>] [--no-git]` (docs/specs/luna-init.md):
-- the command and what it does.
local cli = require("@std.cli")
local config = require("luna.cmd.lib.config")
local fs = require("@std.fs")
local t = require("luna.cmd.lib.i18n")
local templates = require("luna.cmd.init.templates")


local function fail(message, code)
    require("luna.cmd.lib.ui").fail("init", message, code)
end

-- lstat: a broken link with a template's name is a conflict too.
local function exists(path)
    return fs.lstat(path) ~= nil
end

local function basename(path)
    return path:match("([^/]+)/*$") or path
end

-- Absolute path of `path`, which may not exist yet: the nearest existing
-- ancestor resolved, plus the rest.
local function absolute(path)
    local rest = {}
    local current = path
    while true do
        local real = fs.realpath(current)
        if real then
            for i = #rest, 1, -1 do
                real = (real == "/" and "" or real) .. "/" .. rest[i]
            end
            return real
        end
        local parent, name = current:match("^(.*)/([^/]+)/*$")
        if not parent then
            parent, name = ".", current
        end
        rest[#rest + 1] = name
        current = parent == "" and "/" or parent
    end
end

-- The nearest existing directory at or above `path` (absolute).
local function existing(path)
    while not exists(path) do
        path = path:match("^(.*)/[^/]*$")
        path = path == "" and "/" or path
    end
    return path
end

local function inside_git(path)
    while true do
        if exists(path .. "/.git") then
            return true
        end
        if path == "/" then
            return false
        end
        path = path:match("^(.*)/[^/]*$")
        path = path == "" and "/" or path
    end
end

local function write(path, content)
    -- "x": a file that appeared since the conflict check is never overwritten.
    local file, err = fs.open(path, "x", {parents = true})
    if not file then
        fail(err, "E0001")
    end
    local ok, write_err = file:write(content)
    if ok then
        ok, write_err = file:close()
    end
    if not ok then
        fail(write_err, "E0001")
    end
end

-- options: {dir?, name?, git}
local function init(options)

    local dir = options.dir or "."
    local info = fs.stat(dir)
    if info and info.type ~= "dir" then
        fail(t("{path}: not a directory", {path = dir}), "E0610")
    end
    local target = absolute(dir)

    local name = options.name or basename(target)
    if not config.valid_name(name) then
        if options.name then
            fail(t("invalid package name {name}: it must match [a-z][a-z0-9_-]* (at most 64 characters)",
                {name = ("%q"):format(name)}), "E0604")
        end
        fail(t("the directory name {name} is not a valid package name ([a-z][a-z0-9_-]*, at most 64 characters): "
            .. "use --name <name>", {name = ("%q"):format(name)}), "E0604")
    end

    local base = existing(target)
    local project = config.find(base)
    if project == target then
        fail(t("{path} is already a project (it has a {file})", {path = dir, file = config.FILE}), "E0608")
    elseif project then
        fail(t("{path} is already inside the project at {project}", {path = dir, project = project}), "E0608")
    end

    local files = templates.files(name)
    local conflicts = {}
    for _, file in ipairs(files) do
        if exists(target .. "/" .. file[1]) then
            conflicts[#conflicts + 1] = file[1]
        end
    end
    if #conflicts > 0 then
        fail(t("these files already exist, nothing was written:") .. "\n  " .. table.concat(conflicts, "\n  "), "E0609")
    end
    local git = options.git and not inside_git(base)

    for _, file in ipairs(files) do
        write(target .. "/" .. file[1], file[2])
    end
    if git then
        for _, path in ipairs(templates.git.dirs) do
            local ok, mkdir_err = fs.mkdir(target .. "/" .. path, {parents = true})
            if not ok then
                fail(mkdir_err, "E0001")
            end
        end
        for _, file in ipairs(templates.git.files) do
            write(target .. "/" .. file[1], file[2])
        end
    end

    local lines = {dir == "." and t("created project {name} in the current directory", {name = ("%q"):format(name)})
        or t("created project {name} in {path}", {name = ("%q"):format(name), path = dir})}
    for _, file in ipairs(files) do
        lines[#lines + 1] = "  " .. file[1]
    end
    if git then
        lines[#lines + 1] = "  .git/  " .. t("(an empty git repository)")
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = t("next steps:")
    if dir ~= "." then
        lines[#lines + 1] = "  cd " .. dir
    end
    lines[#lines + 1] = "  luna run"
    lines[#lines + 1] = "  luna test"
    lines[#lines + 1] = "  luna build"
    io.stdout:write(table.concat(lines, "\n"), "\n")
end

return cli.command("init [dir]", t("Create a project (Luna.toml, src/, tests/)"), {
    name = cli.string("--name", t("package name (default: the directory's name)")),
    no_git = cli.flag("--no-git", t("do not create a git repository")),
}, function(ctx)
    init({dir = ctx.args.dir, name = ctx.flags.name, git = not ctx.flags.no_git})
end):arg("dir", t("where (default: the current directory; created if missing)"))
    :example("luna init hello", t("a project in ./hello"))
    :epilog(t("Existing files are never overwritten."))
