-- Drives a `luna ... --watch` process for the tests of tests/watch/: it
-- runs detached (its own session and group, like a program in a terminal),
-- its stdout and stderr go to one pipe, and every wait has a deadline, so
-- a missing restart fails with what was printed instead of hanging.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local time = require("@std.time")

local drive = {}
drive.LUNA = os.getenv("LUNA") or assert(env.executable())

local Session = {}
Session.__index = Session

-- args: luna's arguments ({"run", "--watch", "main.lua"}); dir: its cwd.
function drive.start(args, dir)
    local cmd = {drive.LUNA}
    for _, a in ipairs(args) do
        cmd[#cmd + 1] = a
    end
    local child = assert(process.spawn(cmd, {cwd = dir, stdin = "null", stdout = "pipe", stderr = "stdout",
        detach = true}))
    return setmetatable({child = child, output = "", seen = 0, dir = dir}, Session)
end

-- Waits until the output after what was already matched contains `text`
-- (plain), for up to `timeout` seconds (10). Returns that part.
function Session:expect(text, timeout)
    local deadline = time.monotonic() + (timeout or 10)
    while true do
        local at = self.output:find(text, self.seen + 1, true)
        if at then
            local part = self.output:sub(self.seen + 1, at + #text - 1)
            self.seen = at + #text - 1
            return part
        end
        local left = deadline - time.monotonic()
        if left <= 0 then
            error(("expected %q, the output was:\n%s"):format(text, self.output), 2)
        end
        local chunk, _, code = self.child:read(nil, left)
        if not chunk and code ~= "timeout" then
            error(("expected %q, the watcher ended; the output was:\n%s"):format(text, self.output), 2)
        end
        self.output = self.output .. (chunk or "")
    end
end

-- Fails if `text` appears in the next `seconds` (0.6) of output.
function Session:expect_none(text, seconds)
    local deadline = time.monotonic() + (seconds or 0.6)
    while time.monotonic() < deadline do
        local chunk = self.child:read(nil, deadline - time.monotonic())
        self.output = self.output .. (chunk or "")
    end
    if self.output:find(text, self.seen + 1, true) then
        error(("did not expect %q, the output was:\n%s"):format(text, self.output), 2)
    end
end

-- Ends the session the way Ctrl-C does (INT to its whole group) and
-- returns the watcher's result.
function Session:interrupt()
    process.kill(-self.child.pid, "INT")
    local result = assert(self.child:wait(10))
    process.kill(-self.child.pid, "KILL") -- anything left, so a failure never leaks processes
    return result
end

-- Ends a session that is still running as Ctrl-C does: the watcher runs
-- its program in a process group of its own, which only the watcher can
-- end, so a KILL to the watcher's group alone would leave the program
-- behind. KILL only if the watcher does not end in time.
function Session:close()
    if self.child:running() then
        process.kill(-self.child.pid, "INT")
        if not self.child:wait(10) then
            process.kill(-self.child.pid, "KILL")
            self.child:wait(5)
        end
    end
end

-- A temporary directory with `files` ({name = contents}); fn(dir, write)
-- runs inside, `write(name, contents)` saves a file there; everything is
-- removed after.
function drive.project(files, fn)
    local dir = assert(fs.temp_dir({prefix = "luna-watch-test-"}))
    local function write(name, contents)
        assert(fs.write(dir .. "/" .. name, contents, {parents = true}))
    end
    for name, contents in pairs(files) do
        write(name, contents)
    end
    local ok, err = pcall(fn, dir, write)
    fs.remove(dir, {recursive = true})
    if not ok then
        error(err, 0)
    end
end

-- Waits until the process `pid` is gone (5 s at most).
function drive.gone(pid)
    local deadline = time.monotonic() + 5
    while process.kill(pid, 0) and time.monotonic() < deadline do
        time.sleep(0.01)
    end
    return not process.kill(pid, 0)
end

return drive
