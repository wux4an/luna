-- async.thread and async.threads (docs/specs/std-async.md): functions that
-- run on a thread of their own, in a Lua state of their own, with their
-- arguments and results copied.
local async = require("@std.async")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- Runs `source` as a program; -> its result.
local function program(source)
    local dir = assert(fs.temp_dir())
    assert(fs.write(dir .. "/p.lua", 'local async = require("@std.async")\n' .. source))
    local r = assert(process.run({LUNA, "run", dir .. "/p.lua"}, {timeout = 30}))
    fs.remove(dir, {recursive = true})
    return r
end

test.describe("async.thread", function()
    test("runs a function on a thread and returns its results", function()
        local t = async.thread(function(a, b) return a + b, "sum" end, 2, 3)
        test.eq({t:wait()}, {5, "sum"})
        test.eq(t:done(), true)
    end)

    test("the other tasks run while a thread computes", function()
        local ticks = 0
        local ticker = async.spawn(function() while true do async.sleep(0.005) ticks = ticks + 1 end end)
        local t = async.thread(function()
            local clock = os.clock()
            local n = 0
            while os.clock() - clock < 0.2 do n = n + 1 end
            return n > 0
        end)
        test.eq(t:wait(), true)
        ticker:cancel()
        assert(ticks > 10, ticks)
    end)

    test("values are copied: nested and shared tables, cycles, binary strings", function()
        local shared = {1, 2}
        local cycle = {name = "c"}
        cycle.self = cycle
        local back = async.thread(function(value)
            value.seen = true
            return value, value.a == value.b, value.cycle.self == value.cycle
        end, {a = shared, b = shared, cycle = cycle, bytes = "\0\1\255", n = 1.5, yes = true}):wait()
        test.eq({back.seen, back.a, back.bytes, back.n, back.yes}, {true, {1, 2}, "\0\1\255", 1.5, true})
        test.eq({back.a == back.b, back.cycle.self == back.cycle}, {true, true})
        test.eq(shared.seen, nil)                         -- the caller's tables are untouched
    end)

    test("what cannot be copied is an error naming it", function()
        test.raises(function() async.thread(function() end, print) end, "a function cannot be copied")
        local t = async.thread(function() return coroutine.create(function() end) end)
        test.raises(function() t:wait() end, "a thread cannot be copied")
    end)

    test("the function cannot use the locals around it", function()
        local outside = 1
        test.raises(function() async.thread(function() return outside end) end, "outside")
    end)

    test("its errors are raised by wait, values kept", function()
        local t = async.thread(function() error({code = "bad"}) end)
        local ok, err = pcall(t.wait, t)
        test.eq({ok, err}, {false, {code = "bad"}})
        local s = async.thread(function() error("plain", 0) end)
        test.eq({pcall(s.wait, s)}, {false, "plain"})
    end)

    test("a thread requires modules and may use @std.async inside", function()
        local t = async.thread(function()
            local json = require("@std.json")
            local inner = require("@std.async") -- the thread's own: no upvalues
            local results = inner.group(function(g)
                g:spawn(function() inner.sleep(0.01) return 1 end)
                g:spawn(function() return 2 end)
            end)
            return json.encode(results)
        end)
        test.eq(t:wait(), "[1,2]")
    end)

    test("signals are the program's: a thread cannot handle them", function()
        local t = async.thread(function()
            local signal = require("@std.signal")
            local inner = require("@std.async")
            local handled = {pcall(signal.on, "USR1", function() end)}
            local waited = {pcall(inner.signal, "USR1")}
            return handled[2], waited[2]
        end)
        local handled, waited = t:wait()
        assert(handled:find("the program's main state", 1, true), handled)
        assert(waited:find("the program's main state", 1, true), waited)
    end)

    test("cancelling stops the thread's Lua code", function()
        local t = async.thread(function() while true do end end)
        async.sleep(0.02)
        t:cancel("enough")
        local ok, err = pcall(t.wait, t)
        test.eq({ok, async.is_cancelled(err)}, {false, true})
    end)

    test("a failed thread nobody waits for is reported, with where it failed", function()
        local r = program([[
async.thread(function() local x = nil; return x.field end)
async.sleep(0.2)
print("main done")
]])
        test.eq(r.stdout, "main done\n")
        assert(r.stderr:find("attempt to index local 'x'", 1, true), r.stderr)
        assert(r.stderr:find("p.lua:2", 1, true), r.stderr)
    end)
end)

test.describe("async.threads", function()
    test("a pool runs at most size threads at once", function()
        local pool = async.threads({size = 2})
        local tasks = {}
        for i = 1, 6 do
            tasks[i] = pool:run(function(n)
                local clock = os.clock()
                while os.clock() - clock < 0.02 do end
                return n * n
            end, i)
        end
        local results = {}
        for i, t in ipairs(tasks) do results[i] = t:wait() end
        test.eq(results, {1, 4, 9, 16, 25, 36})
        test.eq(pool:peak(), 2)
        test.raises(function() async.threads({size = 0}) end, "size")
    end)
end)
