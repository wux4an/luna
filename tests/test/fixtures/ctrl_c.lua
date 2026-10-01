-- Ctrl-C at a terminal during `luna test`: `luna test` runs detached (its
-- own session and group, as in a terminal), INT goes to its whole group
-- once a test file is running, and nothing may survive.
-- Usage: luna run ctrl_c.lua <luna> <fixture> <pidfile>
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local time = require("@std.time")
local luna, fixture, pidfile = arg[1], arg[2], arg[3]

assert(env.set("LUNA_PIDFILE", pidfile))
local child = assert(process.spawn({luna, "test", "--timeout", "0", fixture}, {detach = true}))
local deadline = time.monotonic() + 10
while not fs.exists(pidfile) do
    assert(time.monotonic() < deadline, "the test file never started")
    time.sleep(0.01)
end
local test_file = tonumber(assert(fs.read(pidfile)))
assert(process.kill(-child.pid, "INT"))
local r = assert(child:wait(10))
deadline = time.monotonic() + 5
while process.kill(test_file, 0) and time.monotonic() < deadline do
    time.sleep(0.01)
end
print(r.signal, process.kill(test_file, 0) and "alive" or "gone")
