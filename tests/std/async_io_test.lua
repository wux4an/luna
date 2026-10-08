-- @std.async and the modules that wait (docs/specs/std-async.md): waits on
-- descriptors, time.sleep and @std.process inside tasks. Each module waits
-- through async only when the program loaded it.
local async = require("@std.async")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local time = require("@std.time")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- The programs the tests run (luna itself: nothing from the host).
local DIR = assert(fs.temp_dir())
local count = 0
test.after_all(function() fs.remove(DIR, {recursive = true}) end)

-- -> the command running `source` as a program.
local function program(source)
    count = count + 1
    local file = ("%s/p%d.lua"):format(DIR, count)
    assert(fs.write(file, 'local async = require("@std.async")\n' .. source))
    return {LUNA, "run", file}
end

-- A program with its stdin and stdout as pipes.
local function spawn_program(source)
    return assert(process.spawn(program(source), {stdin = "pipe", stdout = "pipe"}))
end

-- A program that sleeps `seconds`.
local function sleeper(seconds)
    return program(("require('@std.time').sleep(%g)"):format(seconds))
end

test.describe("waiting on descriptors", function()
    test("ready: the first descriptor ready, or nil and timeout", function()
        local child = spawn_program([[
io.stdout:setvbuf("no")
print(async.ready({0, "r"}, 0.05))          -- nothing on stdin yet
print(async.ready({0, "r", 1, "w"}, 1))     -- stdout can be written at once
print(async.ready({0, "r"}, 5))             -- the parent writes a line
]])
        local next_line = child:lines()
        test.eq(next_line(), "nil\tasync.ready: timeout\ttimeout")
        test.eq(next_line(), "1\tw")
        assert(child:write("x\n"))
        test.eq(next_line(), "0\tr")
        child:close_stdin()
        test.eq(assert(child:wait(5)).code, 0)
    end)

    test("a task waits on its descriptor while the others run", function()
        local child = spawn_program([[
io.stdout:setvbuf("no")
local ticks = 0
local ticker = async.spawn(function() while true do async.sleep(0.01) ticks = ticks + 1 end end)
print("waiting")
async.spawn(function() return async.readable(0, 5) end):wait()
ticker:cancel()
print(ticks > 3)
]])
        local next_line = child:lines()
        test.eq(next_line(), "waiting")
        time.sleep(0.1)
        assert(child:write("go\n"))
        test.eq(next_line(), "true")
        child:close_stdin()
        test.eq(assert(child:wait(5)).code, 0)
    end)

    test("a descriptor epoll refuses is an error result, and nothing stays registered", function()
        -- stdin is /dev/null, which epoll cannot watch.
        local r = assert(process.run(program([[
print(async.readable(0, 1))
print(async.readable(0, 1))
async.spawn(function() print(async.readable(0, 1)) end):wait()
]]), {timeout = 10}))
        local lines = {}
        for line in r.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line:match("^nil\t.*\t(%w+)$") end
        test.eq(lines, {"permission", "permission", "permission"})
    end)

    test("a bad set of descriptors is an error", function()
        test.raises(function() async.ready({0, "x"}) end, '"r" or "w"')
        test.raises(function() async.ready({}) end, "a descriptor")
    end)
end)

test.describe("time.sleep", function()
    test("in tasks it lets the others run", function()
        local started = async.now()
        async.group(function(g)
            for _ = 1, 3 do g:spawn(time.sleep, 0.05) end
        end)
        local took = async.now() - started
        assert(took < 0.12, took)
    end)
end)

test.describe("fs.watch in tasks", function()
    test("watcher:wait lets the others run, and sees the change", function()
        local dir = assert(fs.temp_dir())
        local watcher = assert(fs.watch(dir))
        local ticks = 0
        local ticker = async.spawn(function() while true do async.sleep(0.01) ticks = ticks + 1 end end)
        local quiet = async.spawn(function() return watcher:wait(0.1) end):wait()
        local changed = async.spawn(function() return watcher:wait(5) end)
        async.sleep(0.02)
        assert(fs.write(dir .. "/new.txt", "x"))
        local events = changed:wait()
        ticker:cancel()
        test.eq({#quiet, events[1] and events[1].kind}, {0, "create"})
        assert(ticks > 5, ticks)
        watcher:close()
        fs.remove(dir, {recursive = true})
    end)
end)

test.describe("@std.process in tasks", function()
    test("three runs of a 0.2 s program take about 0.2 s", function()
        local started = async.now()
        local results = async.group(function(g)
            for _ = 1, 3 do g:spawn(function() return assert(process.run(sleeper(0.2))).code end) end
        end)
        local took = async.now() - started
        test.eq(results, {0, 0, 0})
        assert(took < 0.5, took)
    end)

    test("run's timeout and output keep their behavior", function()
        local r = async.spawn(function()
            return assert(process.run(sleeper(5), {timeout = 0.1, grace = 0.1}))
        end):wait()
        test.eq({r.ok, r.timed_out}, {false, true})
        local out = async.spawn(function()
            return assert(process.run(program("io.write(io.read('*a'):upper())"), {stdin = "abc"}))
        end):wait()
        test.eq(out.stdout, "ABC")
    end)

    test("read, lines, write and wait of a spawned child, in a task", function()
        local got = async.spawn(function()
            local child = spawn_program([[
io.stdout:setvbuf("no")
require("@std.time").sleep(0.1)              -- the reader waits meanwhile
for line in io.lines() do print("echo " .. line) end
]])
            assert(child:write("a\n"))
            local first = child:read(6, 5)          -- "echo a" may come in pieces
            while #first < 6 do first = first .. child:read(6 - #first, 5) end
            assert(child:write("b\nc\n"))
            child:close_stdin()
            local next_line = child:lines()
            assert(next_line() == "")               -- the rest of the first line
            local lines, line = {}, next_line()
            while line do lines[#lines + 1] = line line = next_line() end
            return first, lines, assert(child:wait(5)).code
        end)
        local ticks = 0
        local ticker = async.spawn(function() while true do async.sleep(0.005) ticks = ticks + 1 end end)
        local first, lines, code = got:wait()
        ticker:cancel()
        test.eq({first, lines, code}, {"echo a", {"echo b", "echo c"}, 0})
        assert(ticks > 5, ticks)
    end)

    test("wait's timeout in a task; the exit is seen without polling", function()
        local child = assert(process.spawn(sleeper(0.1)))
        local r = {async.spawn(function() return child:wait(0.01) end):wait()}
        test.eq({r[1], r[3]}, {nil, "timeout"})
        local started = async.now()
        test.eq(async.spawn(function() return assert(child:wait()).code end):wait(), 0)
        assert(async.now() - started < 0.5)
    end)

    test("a task cancelled during process.run kills its program", function()
        local t = async.spawn(function() return process.run(sleeper(30)) end)
        async.sleep(0.05)
        local started = async.now()
        t:cancel()
        local ok, err = pcall(t.wait, t)
        test.eq({ok, async.is_cancelled(err)}, {false, true})
        assert(async.now() - started < 2)
    end)
end)

test.describe("signals", function()
    test("async.signal wakes every task waiting for it, and the main code", function()
        local r = assert(process.run(program([[
local signal = require("@std.signal")
local a = async.spawn(function() return async.signal("USR1") end)
local b = async.spawn(function() return async.signal("SIGUSR1") end)
async.spawn(function() async.sleep(0.02) signal.raise("USR1") end)
print(a:wait(), b:wait())
async.spawn(function() async.sleep(0.02) signal.raise("USR2") end)
print(async.signal("USR2"))
]]), {timeout = 10}))
        test.eq({r.stdout, r.stderr}, {"USR1\tUSR1\nUSR2\n", ""})
    end)

    test("a signal that arrives with nobody waiting is kept for the next wait", function()
        local r = assert(process.run(program([[
local signal = require("@std.signal")
async.spawn(function() async.sleep(0.02) signal.raise("USR1") end)
async.signal("USR1")
signal.raise("USR1")                       -- nobody waits now
print(async.timeout(1, async.signal, "USR1"))
]]), {timeout = 10}))
        test.eq(r.stdout, "USR1\n")
    end)

    test("a TERM from outside reaches the main code waiting for it", function()
        local child = spawn_program([[
io.stdout:setvbuf("no")
local term = async.spawn(function() return async.signal("TERM") end)
async.sleep(0)                               -- the handler is in place before "ready"
print("ready")
print("got " .. term:wait())
]])
        test.eq(child:lines()(), "ready")
        assert(child:kill("TERM"))
        local r = assert(child:wait(5))
        test.eq(r.code, 0)
    end)

    test("SIGQUIT prints the tasks and the program goes on", function()
        local child = spawn_program([[
io.stdout:setvbuf("no")
async.spawn({name = "worker"}, function() async.sleep(10) end)
async.sleep(0)
print("ready")
async.sleep(0.3)
print("still here")
async.on_exit({warn = false})
]])
        local next_line = child:lines()
        test.eq(next_line(), "ready")
        assert(child:kill("QUIT"))
        test.eq(next_line(), "still here")
        local r = assert(child:wait(5))
        test.eq(r.code, 0)
        assert(r.stderr:find('task "worker"', 1, true), r.stderr)
    end)
end)
