-- `luna test`: entry of the pipeline. It gets the arguments as `...`.
--   arguments (+ Luna.toml) -> files -> child processes (-j at a time, each
--   with a timeout) -> per-file blocks in discovery order -> summary
-- (docs/specs/luna-test.md, docs/specs/test-robust.md)
local child = require("luna.test.child")
local cli = require("luna.test.cli")
local config = require("luna.project.config")
local discover = require("luna.test.discover")
local from_cwd = require("luna.project.paths").from_cwd
local fs = require("@std.fs")
local internal = require("luna.internal")
local process = require("@std.process")
local time = require("@std.time")

-- User errors: message without a traceback and exit code 1.
local function fail(message)
    io.stderr:write("luna test: ", message, "\n")
    os.exit(1)
end

local options, err = cli.parse({...})
if not options then
    fail(err .. "\n\n" .. cli.usage)
end
if options.help then
    io.stdout:write(cli.usage)
    return
end
if options.file then
    return child.run(options)
end

-- Project mode: no paths, the [test] section of the nearest Luna.toml.
local project
local paths = options.paths
if #paths == 0 then
    local root = config.find(".")
    if root then
        project, err = config.load(root)
        if not project then
            fail(err)
        end
        paths = {}
        for _, path in ipairs(project.test.paths) do
            local absolute = root .. "/" .. path
            if fs.exists(absolute) then -- a default that does not exist is fine
                paths[#paths + 1] = from_cwd(absolute)
            end
        end
    end
end
local jobs = options.jobs or (project and project.test.jobs) or 0
if jobs == 0 then
    jobs = internal.cpus()
end
local timeout = options.timeout or (project and project.test.timeout) or 60

local files
if project and #paths == 0 then
    files = {}
else
    files, err = discover.files(paths)
    if not files then
        fail(err)
    end
end
if #files == 0 then
    io.stdout:write("no tests found\n")
    return
end

-- "<passed> <failed>\n" then name\0message\0 per failure; nil if the child
-- never wrote it (it died or called os.exit before).
local function parse_report(text)
    local passed, failed, rest = (text or ""):match("^(%d+) (%d+)\n(.*)$")
    if not passed then
        return nil
    end
    local failures = {}
    for name, message in rest:gmatch("([^%z]*)%z([^%z]*)%z") do
        failures[#failures + 1] = {name = name, message = message}
    end
    return tonumber(passed), tonumber(failed), failures
end

-- One slot per file, printed in discovery order as soon as it and every
-- file before it are done, so the output does not depend on -j.
local results = {}
local started = time.monotonic()
local self = internal.self_exe()
local running = {} -- indexes of the files whose child runs
local next_file, next_print = 1, 1
local total_passed, total_failed = 0, 0
local summary = {}

local function finish(index, result)
    local file = files[index]
    local slot = results[index]
    local output = result.stdout
    local passed, failed, failures = parse_report(fs.read(slot.report))
    fs.remove(slot.report)
    local how = result.code and ("code %d"):format(result.code) or ("signal %s"):format(result.signal)
    local extra
    if slot.timed_out then
        -- Whatever it reported before the kill is lost with the report.
        passed, failed, failures = 0, 1, {}
        extra = ("timed out after %d s"):format(timeout)
    elseif not passed then
        passed, failed, failures = 0, 1, {}
        extra = ("exited without reporting (%s)"):format(how)
    elseif not result.ok and failed == 0 then
        failed = 1
        extra = ("exited with %s"):format(how)
    end
    failures = failures or {}
    if extra then
        failures[#failures + 1] = {name = file, message = extra}
        output = output .. ("  ✗ %s: %s\n"):format(file, extra)
    end
    slot.text = ("%s%s (%.2f s)\n%s"):format(index > 1 and "\n" or "", file, result.duration, output)
    slot.done = true
    total_passed = total_passed + passed
    total_failed = total_failed + failed
    slot.failures = failures
end

-- Each file runs in its own process group (`group`): a timeout kills the
-- whole tree, and Ctrl-C is forwarded to it. Its stdout and stderr are
-- captured together, in order.
local function start(index)
    local slot = {report = assert(fs.temp_file({prefix = "luna-test-"}))}
    results[index] = slot
    local cmd = {self, "test", "--file", files[index], "--report", slot.report}
    if options.filter then
        cmd[#cmd + 1] = "--filter"
        cmd[#cmd + 1] = options.filter
    end
    slot.child = assert(process.spawn(cmd, {stdin = "null", stdout = "capture", stderr = "stdout", group = true}))
    slot.deadline = timeout > 0 and time.monotonic() + timeout or nil
    running[#running + 1] = index
end

while next_print <= #files do
    while #running < jobs and next_file <= #files do
        start(next_file)
        next_file = next_file + 1
    end
    -- Each running file gets a short wait in turn, which also drains its
    -- output; a file past its deadline is killed with its whole group.
    for i = #running, 1, -1 do
        local index = running[i]
        local slot = results[index]
        if slot.deadline and time.monotonic() >= slot.deadline and not slot.timed_out then
            slot.timed_out = true
            slot.child:kill("KILL")
        end
        local result = slot.child:wait(#running > 1 and 0.005 or 0.05)
        if result then
            process.kill(-slot.child.pid, "KILL") -- anything it left in its group goes too
            table.remove(running, i)
            finish(index, result)
            slot.child = nil
        end
    end
    -- Blocks and the summary follow discovery order, not completion order.
    while next_print <= #files and results[next_print] and results[next_print].done do
        local slot = results[next_print]
        io.stdout:write(slot.text)
        io.stdout:flush()
        for _, failure in ipairs(slot.failures) do
            summary[#summary + 1] = {file = files[next_print], name = failure.name, message = failure.message}
        end
        next_print = next_print + 1
    end
end

if #summary > 0 then
    local lines = {"", "failures:"}
    for _, failure in ipairs(summary) do
        -- A file-level failure (syntax error, timeout, crash) is named after the file.
        lines[#lines + 1] = failure.name == failure.file and ("  " .. failure.file)
            or ("  %s › %s"):format(failure.file, failure.name)
        lines[#lines + 1] = "      " .. (failure.message:match("^[^\n]*") or "")
    end
    io.stdout:write(table.concat(lines, "\n"), "\n")
end
io.stdout:write(("\n%d test(s) in %d file(s): %d passed, %d failed (%.1f s)\n")
    :format(total_passed + total_failed, #files, total_passed, total_failed, time.monotonic() - started))
if total_failed > 0 then
    os.exit(1)
end
