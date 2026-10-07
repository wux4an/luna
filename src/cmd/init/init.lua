-- `luna init [dir] [--name <name>] [--no-git]` (docs/specs/luna-init.md).
-- Receives the arguments as `...`.
local config = require("luna.cmd.lib.config")
local fs = require("@std.fs")
local templates = require("luna.cmd.init.templates")

local USAGE = [[
Usage: luna init [dir] [options]

Creates a Luna project in dir (default: the current directory; created if
missing). Existing files are never overwritten.

  --name <name>   package name (default: the directory's name)
  --no-git        do not create a git repository
  -h, --help      show this help
]]

local function fail(message)
    io.stderr:write("luna init: ", message, "\n")
    os.exit(1)
end

local function parse(args)
    local options = {git = true}
    local i = 1
    while i <= #args do
        local arg = args[i]
        if arg == "-h" or arg == "--help" then
            options.help = true
        elseif arg == "--no-git" then
            options.git = false
        elseif arg == "--name" or arg:match("^%-%-name=") then
            local value = arg:match("^%-%-name=(.*)$")
            if not value then
                i = i + 1
                value = args[i]
            end
            if not value then
                return nil, "--name needs a value"
            end
            options.name = value
        elseif arg:sub(1, 1) == "-" then
            return nil, "unknown option: " .. arg
        elseif options.dir then
            return nil, "only one directory is allowed; extra: " .. arg
        else
            options.dir = arg
        end
        i = i + 1
    end
    return options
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
        fail(err)
    end
    local ok, write_err = file:write(content)
    if ok then
        ok, write_err = file:close()
    end
    if not ok then
        fail(write_err)
    end
end

local options, err = parse({...})
if not options then
    fail(err .. "\n\n" .. USAGE)
end
if options.help then
    io.stdout:write(USAGE)
    return
end

local dir = options.dir or "."
local info = fs.stat(dir)
if info and info.type ~= "dir" then
    fail(dir .. ": not a directory")
end
local target = absolute(dir)

local name = options.name or basename(target)
if not config.valid_name(name) then
    if options.name then
        fail(("invalid package name %q: it must match [a-z][a-z0-9_-]* (at most 64 characters)"):format(name))
    end
    fail(("the directory name %q is not a valid package name ([a-z][a-z0-9_-]*, at most 64 characters): "
        .. "use --name <name>"):format(name))
end

local base = existing(target)
local project = config.find(base)
if project == target then
    fail(("%s is already a project (it has a %s)"):format(dir, config.FILE))
elseif project then
    fail(("%s is already inside the project at %s"):format(dir, project))
end

local files = templates.files(name)
local conflicts = {}
for _, file in ipairs(files) do
    if exists(target .. "/" .. file[1]) then
        conflicts[#conflicts + 1] = file[1]
    end
end
if #conflicts > 0 then
    fail("these files already exist, nothing was written:\n  " .. table.concat(conflicts, "\n  "))
end
local git = options.git and not inside_git(base)

for _, file in ipairs(files) do
    write(target .. "/" .. file[1], file[2])
end
if git then
    for _, path in ipairs(templates.git.dirs) do
        local ok, mkdir_err = fs.mkdir(target .. "/" .. path, {parents = true})
        if not ok then
            fail(mkdir_err)
        end
    end
    for _, file in ipairs(templates.git.files) do
        write(target .. "/" .. file[1], file[2])
    end
end

local lines = {("created project %q in %s"):format(name, dir == "." and "the current directory" or dir)}
for _, file in ipairs(files) do
    lines[#lines + 1] = "  " .. file[1]
end
if git then
    lines[#lines + 1] = "  .git/  (an empty git repository)"
end
lines[#lines + 1] = ""
lines[#lines + 1] = "next steps:"
if dir ~= "." then
    lines[#lines + 1] = "  cd " .. dir
end
lines[#lines + 1] = "  luna run"
lines[#lines + 1] = "  luna test"
lines[#lines + 1] = "  luna build"
io.stdout:write(table.concat(lines, "\n"), "\n")
