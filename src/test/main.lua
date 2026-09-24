-- `luna test`: entry of the pipeline. It gets the arguments as `...`.
--   arguments -> files -> one child process per file -> summary
local child = require("luna.test.child")
local cli = require("luna.test.cli")
local discover = require("luna.test.discover")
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

local files
files, err = discover.files(options.paths)
if not files then
    fail(err)
end
if #files == 0 then
    io.stdout:write("no tests found\n")
    return
end

-- Reads "<passed> <failed>" from the child's report; nil if it never wrote it.
local function read_report(path)
    local handle = io.open(path, "r")
    if not handle then
        return nil
    end
    local text = handle:read("*a")
    handle:close()
    local passed, failed = text:match("^(%d+) (%d+)\n$")
    if not passed then
        return nil
    end
    return tonumber(passed), tonumber(failed)
end

local total_passed, total_failed = 0, 0
for index, file in ipairs(files) do
    io.stdout:write(index > 1 and "\n" or "", file, "\n")
    io.stdout:flush()
    local report = os.tmpname()
    local job = {"test", "--file", file, "--report", report}
    if options.filter then
        job[#job + 1] = "--filter"
        job[#job + 1] = options.filter
    end
    local ok, _, code = internal.run({job}, 1)
    local passed, failed = read_report(report)
    os.remove(report)
    if not passed then
        -- It died or exited (os.exit) before reporting: whatever ran does not
        -- count, the file does, as failed.
        passed, failed = 0, 1
        io.stdout:write(("  ✗ %s: exited without reporting (code %s)\n"):format(file, tostring(code or 0)))
    elseif not ok and failed == 0 then
        failed = 1
        io.stdout:write(("  ✗ %s: exited with code %s\n"):format(file, tostring(code)))
    end
    total_passed = total_passed + passed
    total_failed = total_failed + failed
end

io.stdout:write(("\n%d test(s) in %d file(s): %d passed, %d failed\n")
    :format(total_passed + total_failed, #files, total_passed, total_failed))
if total_failed > 0 then
    os.exit(1)
end
