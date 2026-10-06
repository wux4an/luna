-- @std.signal (docs/specs/std-signal.md). Signals the process sends itself,
-- and children (luna running small scripts: $LUNA in a built binary, see
-- tests/std/binaries.sh) that receive signals from this test.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local signal = require("@std.signal")
local test = require("@std.test")
local time = require("@std.time")

local LUNA = os.getenv("LUNA") or assert(env.executable())

test.describe("in this process", function()
    test("a handler runs before the statement after the signal", function()
        local got
        signal.on("USR1", function(name) got = name end)
        signal.raise("USR1")
        test.eq(got, "USR1")
        signal.default("USR1")
    end)

    test("on returns the previous disposition; restore puts it back", function()
        local function a() end
        local function b() end
        test.eq(signal.on("USR1", a), "default")
        test.eq(signal.on("SIGUSR1", b), a)
        test.eq(signal.ignore("USR1"), b)
        test.eq(signal.default("USR1"), "ignore")
        local count = 0
        local previous = signal.on("USR1", function() count = count + 1 end)
        signal.restore("USR1", "ignore")
        signal.raise("USR1") -- ignored: the process survives
        test.eq(count, 0)
        signal.restore("USR1", previous)
        test.eq(signal.default("USR1"), "default")
    end)

    test("an error in a handler propagates from the interrupted code", function()
        signal.on("USR2", function() error("from the handler", 0) end)
        local ok, err = pcall(function()
            signal.raise("USR2")
            return "not reached"
        end)
        test.eq({ok, err}, {false, "from the handler"})
        signal.default("USR2")
    end)

    test("signals received in a coroutine run when the main thread resumes, in a fixed order", function()
        local log = {}
        signal.on("USR1", function(name) log[#log + 1] = name end)
        signal.on("USR2", function(name) log[#log + 1] = name end)
        coroutine.wrap(function()
            signal.raise("USR2")
            signal.raise("USR1")
            log[#log + 1] = "coroutine"
        end)()
        test.eq(log, {"coroutine", "USR1", "USR2"})
        -- dispatch() receives them inside the coroutine.
        log = {}
        coroutine.wrap(function()
            signal.raise("USR2")
            signal.dispatch()
            log[#log + 1] = "coroutine"
        end)()
        test.eq(log, {"USR2", "coroutine"})
        signal.default("USR1")
        signal.default("USR2")
    end)

    test("the program's own debug hook is kept", function()
        local calls = 0
        debug.sethook(function() calls = calls + 1 end, "", 1000)
        signal.on("USR1", function() end)
        signal.raise("USR1")
        local x = 0
        for i = 1, 10000 do x = x + i end
        local hook, mask, count = debug.gethook()
        debug.sethook()
        signal.default("USR1")
        test.eq({type(hook), mask, count}, {"function", "", 1000})
        assert(calls > 0, "the program's hook stopped running")
    end)

    test("KILL, STOP and unknown names raise", function()
        test.raises(function() signal.on("KILL", function() end) end, "KILL cannot be handled")
        test.raises(function() signal.ignore("STOP") end, "STOP cannot be handled")
        test.raises(function() signal.raise("NOPE") end, "unknown signal")
        test.raises(function() signal.on("INT", "x") end, "function expected")
    end)

    test("names", function()
        test.eq(signal.names(), {"INT", "TERM", "HUP", "QUIT", "USR1", "USR2", "WINCH", "PIPE", "ALRM", "CHLD", "CONT",
                                 "TSTP"})
    end)
end)

test.describe("children", function()
    local dir = assert(fs.temp_dir())

    -- Starts `luna run` on a script and waits for its "ready" line.
    local function start(name, source, opts)
        local file = dir .. "/" .. name
        assert(fs.write(file, 'local signal = require("@std.signal")\nlocal time = require("@std.time")\n' .. source))
        local child = assert(process.spawn({LUNA, "run", file},
            {stdout = "pipe", stderr = "null", stdin = opts and opts.stdin or "null"}))
        local line = assert(child:read(6, 30))
        test.eq(line, "ready\n")
        return child
    end

    local function rest(child)
        local out = {}
        while true do
            local chunk = child:read(nil, 30)
            if not chunk then break end
            out[#out + 1] = chunk
        end
        return table.concat(out)
    end

    test("INT stops a long computation within milliseconds", function()
        local child = start("busy.lua", [[
signal.on("INT", function() io.write("bye\n"); os.exit(130) end)
io.write("ready\n"); io.stdout:flush()
local x = 0
while true do x = x + 1 end
]])
        local sent = time.monotonic()
        assert(child:kill("INT"))
        test.eq(rest(child), "bye\n")
        local result = assert(child:wait(30))
        test.eq(result.code, 130)
        assert(time.monotonic() - sent < 1, "the handler took too long")
    end)

    test("TERM: the handler cleans up and exits with its code", function()
        local marker = dir .. "/cleaned"
        local child = start("term.lua", ([[
signal.on("TERM", function()
    local f = assert(io.open(%q, "w")); f:write("yes"); f:close()
    os.exit(3)
end)
io.write("ready\n"); io.stdout:flush()
while true do time.sleep(0.01) end
]]):format(marker))
        assert(child:kill("TERM"))
        test.eq(assert(child:wait(30)).code, 3)
        test.eq(fs.read(marker), "yes")
    end)

    test("INT during a sleep is handled when the sleep returns", function()
        local child = start("sleep.lua", [[
signal.on("INT", function() io.write("handled\n") end)
io.write("ready\n"); io.stdout:flush()
time.sleep(0.5)
io.write("woke\n")
]])
        assert(child:kill("INT"))
        test.eq(rest(child), "handled\nwoke\n")
        test.eq(assert(child:wait(30)).code, 0)
    end)

    test("children start with the default dispositions", function()
        signal.ignore("TERM")
        local child = start("plain.lua", 'io.write("ready\\n"); io.stdout:flush(); while true do time.sleep(0.01) end')
        signal.default("TERM")
        assert(child:kill("TERM"))
        test.eq(assert(child:wait(30)).signal, "TERM")
    end)

    test("a handled signal does not break a blocking read", function()
        local child = start("read.lua", [[
local got = 0
signal.on("USR1", function() got = got + 1 end)
io.write("ready\n"); io.stdout:flush()
local line = io.read("*l")
io.write(tostring(line), " ", got, "\n")
]], {stdin = "pipe"})
        assert(child:kill("USR1"))
        time.sleep(0.2) -- the child is blocked in read when the signal arrives
        assert(child:write("hello\n"))
        child:close_stdin()
        test.eq(rest(child), "hello 1\n")
        test.eq(assert(child:wait(30)).code, 0)
    end)

    test("a handler set while @std.process forwards signals to a group stays after it", function()
        -- A child in its own group makes @std.process forward HUP; when it
        -- ends, the disposition from before must not replace this one.
        assert(fs.write(dir .. "/wait.lua", 'io.read("*a")'))
        local child = assert(process.spawn({LUNA, "run", dir .. "/wait.lua"}, {group = true, stdin = "pipe", stdout = "null"}))
        local got
        signal.on("HUP", function(name) got = name end)
        child:close_stdin()
        test.eq(assert(child:wait(30)).code, 0)
        signal.raise("HUP")
        test.eq(got, "HUP")
        signal.default("HUP")
    end)

    fs.remove(dir, {recursive = true})
end)
