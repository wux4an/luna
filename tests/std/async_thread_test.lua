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

test.describe("found by review", function()
    test("a thread has a stack as deep as the main code's", function()
        local t = async.thread(function(n)
            local function deep(k)
                if k == 0 then return "deep" end
                return (("x"):gsub("x", function() return deep(k - 1) end))
            end
            return deep(n)
        end, 150)
        test.eq(t:wait(), "deep")
    end)

    test("cancelling reaches code in a coroutine, and a pcall does not stop it", function()
        local in_coroutine = async.thread(function() coroutine.wrap(function() while true do end end)() end)
        local in_pcall = async.thread(function()
            while true do pcall(function() for _ = 1, 1e5 do end end) end
        end)
        async.sleep(0.02)
        in_coroutine:cancel()
        in_pcall:cancel()
        local a = {pcall(in_coroutine.wait, in_coroutine)}
        local b = {pcall(in_pcall.wait, in_pcall)}
        test.eq({a[1], async.is_cancelled(a[2]), b[1], async.is_cancelled(b[2])}, {false, true, false, true})
    end)

    test("the program ends when the main code ends during a thread's loop", function()
        local r = program([[
async.on_exit({warn = false})
async.thread(function() while true do pcall(function() end) end end)
async.sleep(0.02)
print("main done")
]])
        test.eq({r.stdout, r.code}, {"main done\n", 0})
    end)

    test("a thread starts threads of its own", function()
        local t = async.thread(function()
            local inner = require("@std.async")
            return inner.thread(function(x) return x * 2 end, 21):wait()
        end)
        test.eq(t:wait(), 42)
    end)

    test("signals are never delivered to a thread", function()
        local t = async.thread(function()
            local status = assert(require("@std.fs").read("/proc/thread-self/status"))
            return status:match("SigBlk:%s*(%x+)")
        end)
        local blocked = t:wait()
        assert(blocked and blocked:find("[1-9a-f]"), blocked)
    end)

    test("a thread's descriptors are closed when its result is taken", function()
        local fs = require("@std.fs")
        local function open_fds() return #assert(fs.list("/proc/self/fd")) end
        collectgarbage("stop")
        local before = open_fds()
        for _ = 1, 20 do async.thread(function() return 1 end):wait() end
        local after = open_fds()
        collectgarbage("restart")
        test.eq(after, before)
    end)

    test("argument errors point at the caller; C functions are refused", function()
        local ok, err = pcall(function()
            local t = async.thread(function() end, print)
            return t
        end)
        test.eq(ok, false)
        assert(err:find("async_thread_test.lua", 1, true) and err:find("a function cannot be copied", 1, true), err)
        test.raises(function() async.thread(print) end, "a Lua function expected")
        local pool = async.threads({size = 1})
        test.raises(function() pool:run(function() end, print) end, "a function cannot be copied")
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

test("@std.crypto is safe in several threads at once", function()
    local pool = async.threads({size = 4})
    local tasks = {}
    for i = 1, 8 do
        tasks[i] = pool:run(function(n)
            local crypto = require("@std.crypto")
            local last
            for _ = 1, 200 do
                local pair = crypto.ecdsa.keypair("P-256")
                last = crypto.hash("sha256", tostring(n)) and pair ~= nil
            end
            return last
        end, i)
    end
    for i = 1, 8 do test.eq(tasks[i]:wait(), true) end
end)
