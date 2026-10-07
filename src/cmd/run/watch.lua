-- `luna run --watch [--clear] [file] [-- args...]` (docs/specs/run-watch.md).
-- Runs the program as `luna run` in its own process group, watches the files
-- it loads (its load trace) and restarts it when one changes. Receives the
-- arguments of `luna run` as `...`.
local config = require("luna.cmd.lib.config")
local from_cwd = require("luna.cmd.lib.paths").from_cwd
local fs = require("@std.fs")
local internal = require("luna.internal")
local process = require("@std.process")

local function fail(message)
    io.stderr:write("luna run: ", message, "\n")
    os.exit(1)
end

-- Flags come before the file: what follows the file is the program's.
local watch, clear = false, false
-- luna_runtime_main puts the first argument in arg[0] and the rest in `...`.
local args = {arg[0], ...}
local i = 1
while args[i] == "--watch" or args[i] == "--clear" do
    if args[i] == "--watch" then watch = true else clear = true end
    i = i + 1
end
if not watch then
    fail("--clear needs --watch")
end
local rest = {}
for j = i, #args do
    rest[#rest + 1] = args[j]
end

-- The entry, and the project's Luna.toml (always watched, with the entry:
-- a syntax error at the first start is fixed by saving it).
local entry, project_file
if rest[1] == nil or rest[1] == "--" then
    local root = config.find(".")
    if not root then
        fail("no script and no Luna.toml in this directory or above: "
            .. "pass a file (luna run --watch app.lua) or create a project (luna init)")
    end
    local project, err = config.load(root)
    if not project then
        fail(err)
    end
    entry = root .. "/" .. project.build.entry
    project_file = root .. "/" .. config.FILE
else
    entry = assert(fs.absolute(rest[1]))
    local root = config.find(entry:match("^(.*)/[^/]*$"))
    project_file = root and root .. "/" .. config.FILE
end

local cmd = {internal.self_exe(), "run"}
for _, arg in ipairs(rest) do
    cmd[#cmd + 1] = arg
end

-- Separators go to stderr, dimmed on a terminal.
local tty = fs.stderr:is_terminal()
local function separator(text)
    io.stdout:flush()
    local dim, reset = "", ""
    if tty then
        dim, reset = "\27[2m", "\27[0m"
    end
    io.stderr:write(dim, "── ", text, " ──", reset, "\n")
    io.stderr:flush()
end

local watcher = assert(fs.watch())
local watched, watched_count = {}, 0
local function watch_file(file)
    if not watched[file] and watcher:add(file) then
        watched[file] = true
        watched_count = watched_count + 1
    end
end
watch_file(entry)
if project_file and fs.exists(project_file) then
    watch_file(project_file)
end

local trace = assert(fs.temp_file({prefix = "luna-watch-"}))
local trace_read = 0
local run_started -- mtime of the emptied trace: when this run began, on the file system's clock

-- Watches the files the program loaded since the last call. Returns the
-- first one modified after the run began: it changed between being loaded
-- and being watched, which the watcher itself could not see.
local function read_trace()
    local data = fs.read(trace) or ""
    local late
    if #data > trace_read then
        for file in data:sub(trace_read + 1):gmatch("[^\n]+") do
            if not watched[file] then
                watch_file(file)
                local info = fs.stat(file)
                if not late and info and run_started and info.mtime > run_started then
                    late = file
                end
            end
        end
        trace_read = #data
    end
    return late
end

local child
local function start()
    assert(fs.write(trace, ""))
    trace_read = 0
    run_started = assert(fs.stat(trace)).mtime
    if clear then
        io.stdout:write("\27[2J\27[H")
        io.stdout:flush()
    end
    local err
    child, err = process.spawn(cmd, {stdin = "inherit", stdout = "inherit", stderr = "inherit", group = true,
        env = {LUNA_TRACE = trace}})
    if not child then
        fs.remove(trace)
        fail(err)
    end
end

-- TERM, then KILL after 1 s; anything left in its group goes too.
local function stop()
    if child:running() then
        child:kill("TERM")
        if not child:wait(1) then
            child:kill("KILL")
            child:wait()
        end
    end
    process.kill(-child.pid, "KILL")
end

local function plural(count, word)
    return ("%d %s%s"):format(count, word, count == 1 and "" or "s")
end

start()
local reported = false
while true do
    local events = assert(watcher:wait(0.1))
    local late = read_trace()
    if not reported and not child:running() then
        local result = assert(child:wait())
        late = late or read_trace()
        local how = result.code and ("exited with code %d"):format(result.code)
            or ("killed by signal %s"):format(result.signal)
        separator(("%s · watching %s"):format(how, plural(watched_count, "file")))
        reported = true
    end
    if late and #events == 0 then
        events = {{path = late, kind = "modify"}}
    end
    if #events > 0 then
        local what = #events == 1 and from_cwd(events[1].path) .. " changed"
            or plural(#events, "file") .. " changed"
        separator("restarting: " .. what)
        stop()
        start()
        reported = false
    end
end
