-- `luna test --file <file> --report <path>`: runs a test file in this
-- process, with the same state as `luna run` (package.path, arg), and
-- leaves "<passed> <failed>" in the report. If the process dies earlier,
-- the report stays empty and the parent counts the file as failed.
local child = {}

-- Traceback without the frames of luna test (everything after the xpcall
-- that runs the file).
local function traceback(err)
    local trace = debug.traceback(tostring(err), 2)
    return (trace:gsub("\n%s*%[C%]: in function 'xpcall'.*$", ""))
end

-- options: {file, report, filter}
function child.run(options)
    local file = options.file
    -- Same as `luna run` (src/cmd/cmd_run.c): modules next to the file and in
    -- its lib/, no C modules.
    local dir = file:match("^(.*)/[^/]*$") or "."
    package.path = dir .. "/?.lua;" .. dir .. "/lib/?.lua"
    package.cpath = ""
    arg = {[0] = file}

    local test = require("@std.test")
    test._state.filter = options.filter

    local chunk, err = loadfile(file)
    if chunk then
        local ok, trace = xpcall(chunk, traceback)
        err = not ok and trace or nil
    end
    if err then
        test._report(file, false, err)
    end

    local state = test._state
    local report = assert(io.open(options.report, "w"))
    report:write(state.passed, " ", state.failed, "\n")
    report:close()
    io.stdout:flush()
    os.exit(state.failed == 0 and 0 or 1)
end

return child
