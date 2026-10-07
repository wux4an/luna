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
