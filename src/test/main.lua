-- `luna test`: entry of the pipeline. It gets the arguments as `...`.
--   arguments (+ Luna.toml) -> files -> child processes (-j at a time, each
--   with a timeout) -> per-file blocks in discovery order -> summary
-- (docs/specs/luna-test.md, docs/specs/test-robust.md)
local child = require("luna.test.child")
local cli = require("luna.test.cli")
local config = require("luna.project.config")
local discover = require("luna.test.discover")
local from_cwd = require("luna.project.paths").from_cwd
local internal = require("luna.internal")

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
            if internal.stat(absolute) then -- a default that does not exist is fine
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

local function read_all(path)
    local handle = io.open(path, "rb")
    if not handle then
        return nil
    end
    local text = handle:read("*a")
    handle:close()
    return text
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
local pool = internal.pool()
local started = internal.now()
local by_id = {}
local next_file, next_print, running = 1, 1, 0
local total_passed, total_failed = 0, 0
local summary = {}

local function finish(index, code, timed_out, seconds)
    local file = files[index]
    local slot = results[index]
    local output = read_all(slot.output) or ""
    local passed, failed, failures = parse_report(read_all(slot.report))
    os.remove(slot.output)
    os.remove(slot.report)
    local extra
    if timed_out then
        -- Whatever it reported before the kill is lost with the report.
        passed, failed, failures = 0, 1, {}
        extra = ("timed out after %d s"):format(timeout)
    elseif not passed then
        passed, failed, failures = 0, 1, {}
        extra = ("exited without reporting (code %d)"):format(code)
    elseif code ~= 0 and failed == 0 then
        failed = 1
        extra = ("exited with code %d"):format(code)
    end
    failures = failures or {}
    if extra then
        failures[#failures + 1] = {name = file, message = extra}
        output = output .. ("  ✗ %s: %s\n"):format(file, extra)
    end
    slot.text = ("%s%s (%.2f s)\n%s"):format(index > 1 and "\n" or "", file, seconds, output)
    slot.done = true
    total_passed = total_passed + passed
    total_failed = total_failed + failed
    slot.failures = failures
end

while next_print <= #files do
    while running < jobs and next_file <= #files do
        local index = next_file
        local slot = {output = os.tmpname(), report = os.tmpname()}
        results[index] = slot
        local job = {"test", "--file", files[index], "--report", slot.report}
        if options.filter then
            job[#job + 1] = "--filter"
            job[#job + 1] = options.filter
        end
        by_id[pool:spawn(job, slot.output, timeout)] = index
        running = running + 1
        next_file = next_file + 1
    end
    local id, code, timed_out, seconds = pool:wait()
    if id then
        running = running - 1
        finish(by_id[id], code, timed_out, seconds)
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
    :format(total_passed + total_failed, #files, total_passed, total_failed, internal.now() - started))
if total_failed > 0 then
    os.exit(1)
end
