-- @std.async (docs/specs/std-async.md): tasks, sleeps, groups, cancellation,
-- timeouts, scopes, waits through pcall and user coroutines, errors never
-- lost, and what happens at the end of the program (child programs).
local async = require("@std.async")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- Runs `source` as a program; -> its result (stdout, stderr, code).
local function program(source)
    local dir = assert(fs.temp_dir())
    assert(fs.write(dir .. "/p.lua", 'local async = require("@std.async")\n' .. source))
    local r = assert(process.run({LUNA, "run", dir .. "/p.lua"}, {timeout = 30}))
    fs.remove(dir, {recursive = true})
    return r
end

test.describe("tasks", function()
    test("a detached task is outside its parent's scopes: a timeout there does not cancel it", function()
        local inner, detached
        local r = {async.timeout(0.05, function()
            inner = async.spawn(function() async.sleep(0.2) return "inner" end)
            detached = async.spawn({detached = true}, function() async.sleep(0.2) return "detached" end)
            async.sleep(1)
        end)}
        test.eq(r[3], "timeout")
        test.eq(detached:wait(), "detached")
        local ok, err = pcall(inner.wait, inner)
        test.eq({ok, async.is_cancelled(err)}, {false, true})
    end)

    test("tasks run while the main code waits, in the order their sleeps end", function()
        local order = {}
        for i = 1, 3 do
            async.spawn(function() async.sleep(0.02 * (4 - i)) order[#order + 1] = i end)
        end
        async.sleep(0.1)
        test.eq(order, {3, 2, 1})
    end)

    test("a thousand tasks sleeping 10 ms take about 10 ms, not 10 s", function()
        local started = async.now()
        local results = async.group(function(g)
            for i = 1, 1000 do g:spawn(function() async.sleep(0.01) return i end) end
        end)
        local took = async.now() - started
        test.eq({#results, results[1], results[1000]}, {1000, 1, 1000})
        assert(took < 0.5, took)
    end)

    test("wait returns the results and raises the error; spawn passes arguments", function()
        local t = async.spawn(function(a, b) async.sleep(0) return a + b, "x" end, 1, 2)
        test.eq({t:wait()}, {3, "x"})
        test.eq(t:done(), true)
        local bad = async.spawn(function() error({code = "boom"}) end)
        local ok, err = pcall(bad.wait, bad)
        test.eq({ok, err}, {false, {code = "boom"}})
    end)

    test("names and the list of tasks", function()
        local t = async.spawn({name = "sleeper"}, function() async.sleep(10) end)
        async.sleep(0)
        local found
        for _, info in ipairs(async.tasks()) do
            if info.name == "sleeper" then found = info end
        end
        test.eq(found, {name = "sleeper", status = "waiting", waiting_for = "sleep 10s"})
        assert(async.dump():find('task "sleeper" (waiting, waiting for sleep 10s)', 1, true))
        t:cancel()
        async.sleep(0)
        test.eq(t:done(), true)
    end)
end)

test.describe("cancellation", function()
    test("a cancelled task gets the error at its wait, not between waits", function()
        local steps = {}
        local t = async.spawn(function()
            steps[#steps + 1] = "before"
            async.sleep(10)
            steps[#steps + 1] = "never"
        end)
        async.sleep(0)
        t:cancel("stop")
        local ok, err = pcall(t.wait, t)
        test.eq({ok, steps, async.is_cancelled(err), err.reason}, {false, {"before"}, true, "stop"})
    end)

    test("shield: the clean-up finishes; the cancellation comes at the next wait", function()
        local log = {}
        local t = async.spawn(function()
            local _, err = pcall(async.sleep, 10)
            log[#log + 1] = async.is_cancelled(err) and "cancelled" or "?"
            async.shield(function()
                async.sleep(0.01)
                log[#log + 1] = "cleaned"
            end)
        end)
        async.sleep(0)
        t:cancel()
        t:wait()
        test.eq(log, {"cancelled", "cleaned"})
    end)

    test("timeout: results in time, nil and timeout after; everything inside is cancelled", function()
        test.eq({async.timeout(1, function() async.sleep(0.01) return "on time" end)}, {"on time"})
        local inner_cancelled = false
        local value, message, code = async.timeout(0.02, function()
            async.group(function(g)
                g:spawn(function()
                    local _, err = pcall(async.sleep, 10)
                    inner_cancelled = async.is_cancelled(err)
                    error(err, 0)
                end)
            end)
        end)
        test.eq({value, message, code, inner_cancelled}, {nil, "async.timeout: 0.02s passed", "timeout", true})
    end)

    test("nested timeouts: the nearest one wins; the outer one is not confused", function()
        local outer = {async.timeout(1, function()
            local inner = {async.timeout(0.01, function() async.sleep(1) end)}
            return inner[3], "outer went on"
        end)}
        test.eq(outer, {"timeout", "outer went on"})
    end)

    test("a scope cancelled from elsewhere; deadline", function()
        local scope = async.scope()
        local t = async.spawn(function() return scope:run(function() async.sleep(10) end) end)
        async.sleep(0)
        scope:cancel("enough")
        test.eq({t:wait()}, {nil, "async: cancelled: enough", "cancelled"})
        test.eq(select(3, async.deadline(async.now() + 0.01, async.sleep, 1)), "timeout")
    end)
end)

test.describe("groups", function()
    test("results in the order of spawn; limit", function()
        local running, peak = 0, 0
        local results = async.group(function(g)
            g:limit(3)
            for i = 1, 10 do
                g:spawn(function()
                    running = running + 1
                    peak = math.max(peak, running)
                    async.sleep(0.005)
                    running = running - 1
                    return i * i
                end)
            end
        end)
        test.eq({results[1], results[10], #results, peak}, {1, 100, 10, 3})
    end)

    test("one fails: the others are cancelled and the error is raised after they end", function()
        local cancelled = 0
        local ok, err = pcall(async.group, function(g)
            for _ = 1, 3 do
                g:spawn(function()
                    local slept, e = pcall(async.sleep, 10)
                    if not slept and async.is_cancelled(e) then cancelled = cancelled + 1 end
                    error(e, 0)
                end)
            end
            g:spawn(function() async.sleep(0.01) error("boom", 0) end)
        end)
        test.eq({ok, err, cancelled}, {false, "boom", 3})
    end)

    test("a task cancelled while waiting for a place does not take the next one's", function()
        local results = async.group(function(g)
            g:limit(1)
            g:spawn(function() async.sleep(0.01) return "first" end)
            -- Both wait for the place; the first of them is cancelled.
            local gone = async.spawn(function() g:spawn(function() return "never" end) end)
            local waiting = async.spawn(function() g:spawn(function() return "third" end) end)
            async.sleep(0)
            gone:cancel()
            waiting:wait()
        end)
        test.eq(results, {"first", "third"})
    end)

    test("all, race and settle", function()
        test.eq({async.all(function() async.sleep(0.01) return 1 end, function() return 2 end)}, {1, 2})
        test.eq({async.race(function() async.sleep(1) return "slow" end, function() async.sleep(0.01) return "fast" end)},
                {"fast"})
        local outcomes = async.settle(function() return "a" end, function() error("b", 0) end)
        test.eq(outcomes, {{ok = true, value = "a"}, {ok = false, error = "b"}})
    end)
end)

test.describe("channels", function()
    test("unbuffered: a send waits for its receiver, values arrive in order", function()
        local ch = async.channel()
        local log = {}
        local producer = async.spawn(function()
            for i = 1, 3 do
                ch:send(i)
                log[#log + 1] = "sent " .. i
            end
            ch:close()
        end)
        async.sleep(0)
        test.eq(log, {})                                  -- nobody received yet
        local got = {}
        local v = ch:receive()
        while v ~= nil do
            got[#got + 1] = v
            v = ch:receive()
        end
        producer:wait()
        test.eq({got, #log}, {{1, 2, 3}, 3})
        test.eq({ch:receive()}, {nil, "async: the channel is closed", "closed"})
    end)

    test("buffered: sends go on until the buffer is full", function()
        local ch = async.channel(2)
        test.eq({ch:send("a"), ch:send("b")}, {true, true})
        test.eq({ch:try_send("c")}, {nil, "async: the channel is full", "full"})
        local t = async.spawn(function() return ch:send("c") end)
        async.sleep(0)
        test.eq(t:done(), false)
        test.eq(ch:receive(), "a")
        test.eq({t:wait()}, {true})
        test.eq({ch:receive(), ch:receive()}, {"b", "c"})
        test.eq({ch:try_receive()}, {nil, "async: the channel is empty", "empty"})
    end)

    test("closing: receivers drain the buffer, then everyone gets closed", function()
        local ch = async.channel(4)
        ch:send(1)
        ch:send(2)
        local waiting_sender = async.channel()
        local s = async.spawn(function() return waiting_sender:send("x") end)
        async.sleep(0)
        ch:close()
        waiting_sender:close()
        test.eq({ch:receive(), ch:receive()}, {1, 2})
        test.eq(select(3, ch:receive()), "closed")
        test.eq({s:wait()}, {nil, "async: the channel is closed", "closed"})
        test.eq({ch:send(3)}, {nil, "async: the channel is closed", "closed"})
        test.raises(function() ch:send(nil) end, "a value expected")
    end)

    test("items: workers share the jobs until the channel is closed", function()
        local jobs = async.channel(10)
        local done = {}
        async.group(function(g)
            for _ = 1, 3 do
                g:spawn(function()
                    local next_job = jobs:items()
                    local job = next_job()
                    while job do
                        async.sleep(0.001)
                        done[#done + 1] = job
                        job = next_job()
                    end
                end)
            end
            for i = 1, 9 do jobs:send(i) end
            jobs:close()
        end)
        table.sort(done)
        test.eq(done, {1, 2, 3, 4, 5, 6, 7, 8, 9})
        -- In the main code a for loop works: it waits by running the loop.
        local ch = async.channel()
        async.spawn(function() ch:send("x") ch:send("y") ch:close() end)
        local seen = {}
        for v in ch:items() do seen[#seen + 1] = v end
        test.eq(seen, {"x", "y"})
    end)

    test("a wait in a for iterator inside a task is a clear error", function()
        local ch = async.channel()
        local t = async.spawn(function() for v in ch:items() do error(v) end end)
        local ok, err = pcall(t.wait, t)
        test.eq(ok, false)
        assert(tostring(err):find("cannot wait inside a for iterator or a metamethod", 1, true), err)
    end)

    test("a cancelled receiver leaves nothing behind", function()
        local ch = async.channel()
        local t = async.spawn(function() return ch:receive() end)
        async.sleep(0)
        t:cancel()
        async.sleep(0)
        local r = async.spawn(function() return ch:receive() end)
        async.sleep(0)
        ch:send("for r")
        test.eq(r:wait(), "for r")
    end)
end)

test.describe("select", function()
    test("the first ready case, in order; a send case", function()
        local a, b = async.channel(1), async.channel(1)
        b:send("from b")
        test.eq({async.select({{a, "receive"}, {b, "receive"}})}, {2, "from b"})
        test.eq({async.select({{a, "send", 1}, {b, "receive"}})}, {1, true})
        test.eq(a:receive(), 1)
    end)

    test("waits on every case; the one that fires wins and the others are left clean", function()
        local a, b = async.channel(), async.channel()
        async.spawn(function() async.sleep(0.01) b:send("late") end)
        test.eq({async.select({{a, "receive"}, {b, "receive"}})}, {2, "late"})
        -- a's receiver from the select is gone: this send finds no one.
        test.eq({a:try_send(1)}, {nil, "async: the channel is full", "full"})
    end)

    test("timeout and closed channels", function()
        local a = async.channel()
        test.eq({async.select({{a, "receive"}, {timeout = 0.01}})}, {2})
        a:close()
        test.eq({async.select({{a, "receive"}, {timeout = 1}})}, {1, nil, "async: the channel is closed", "closed"})
        test.raises(function() async.select({{a, "peek"}}) end, "receive")
    end)
end)

test.describe("semaphore, event and mutex", function()
    test("a semaphore lets n tasks in at a time, and releases on errors", function()
        local sem = async.semaphore(2)
        local inside, peak = 0, 0
        async.group(function(g)
            for _ = 1, 6 do
                g:spawn(function()
                    sem:with(function()
                        inside = inside + 1
                        peak = math.max(peak, inside)
                        async.sleep(0.002)
                        inside = inside - 1
                    end)
                end)
            end
        end)
        test.eq(peak, 2)
        test.eq((pcall(sem.with, sem, function() error("x", 0) end)), false)
        test.eq({sem:try_acquire(), sem:try_acquire(), sem:try_acquire()}, {true, true, false})
        sem:release()
        sem:release()
        test.raises(function() sem:release() end, "released more times than acquired")
    end)

    test("an event wakes every task waiting for it", function()
        local ready = async.event()
        local woken = 0
        for _ = 1, 3 do async.spawn(function() ready:wait() woken = woken + 1 end) end
        async.sleep(0)
        test.eq({woken, ready:is_set()}, {0, false})
        ready:set()
        async.sleep(0)
        test.eq(woken, 3)
        ready:wait()                                     -- already set: no wait
        ready:clear()
        test.eq(ready:is_set(), false)
    end)

    test("a mutex keeps a section that waits to one task at a time", function()
        local mutex = async.mutex()
        local value = 0
        async.group(function(g)
            for _ = 1, 5 do
                g:spawn(function()
                    mutex:with(function()
                        local v = value
                        async.sleep(0.001)
                        value = v + 1
                    end)
                end)
            end
        end)
        test.eq(value, 5)
        mutex:lock()
        test.raises(function() mutex:lock() end, "already holds")
        local other = async.spawn(function() mutex:unlock() end)
        test.raises(function() other:wait() end, "not held by this task")
        mutex:unlock()
    end)
end)

test.describe("waits through pcall and coroutines", function()
    test("in a task, a wait inside pcall and xpcall", function()
        local t = async.spawn(function()
            local a = {pcall(function() async.sleep(0.01) return "in pcall" end)}
            local b = {xpcall(function() async.sleep(0.01) error("x", 0) end, function(m) return "handled " .. m end)}
            return a, b
        end)
        local a, b = t:wait()
        test.eq({a, b}, {{true, "in pcall"}, {false, "handled x"}})
    end)

    test("a user's generator that waits, in a task and in the main code", function()
        local function numbers()
            return coroutine.wrap(function()
                for i = 1, 3 do
                    async.sleep(0.001)
                    coroutine.yield(i)
                end
            end)
        end
        -- Called by hand: Lua 5.1 calls a generic for's iterator through a
        -- C boundary, so it cannot wait (docs/specs/std-async.md).
        local function sum(gen)
            local total = 0
            local n = gen()
            while n do total, n = total + n, gen() end
            return total
        end
        test.eq(async.spawn(function() return sum(numbers()) end):wait(), 6)
        test.eq(sum(numbers()), 6)
    end)

    test("the main code waiting on what nothing can wake is a deadlock error, not a hang", function()
        local r = program([[
local stuck = async.spawn({name = "stuck"}, function() async.scope():run(function() end) end)
local blocked = async.spawn(function() local never = async.spawn(function() end) end)
local t = async.spawn(function() end)
t:wait()
local a = async.spawn({name = "a"}, function() end)
a:wait()
-- A task waiting for a task that is waiting for the first one:
local first, second
first = async.spawn({name = "first"}, function() async.sleep(0) second:wait() end)
second = async.spawn({name = "second"}, function() async.sleep(0) first:wait() end)
first:wait()
]])
        test.eq(r.code, 1)
        assert(r.stderr:find("async: deadlock: the main code waits for", 1, true), r.stderr)
    end)
end)

test.describe("errors are never lost", function()
    test("a failed task nobody waits for is reported", function()
        local r = program([[
async.spawn({name = "worker"}, function() async.sleep(0.01) error("lost?", 0) end)
async.sleep(0.05)
print("main done")
]])
        test.eq(r.stdout, "main done\n")
        assert(r.stderr:find('async: task "worker" failed: lost?', 1, true), r.stderr)
    end)

    test("a task that yields on its own is an error, reported", function()
        local r = program([[
local t = async.spawn(function() coroutine.yield("x") end)
print(pcall(t.wait, t))
]])
        assert(r.stdout:find("a task yielded outside a wait", 1, true), r.stdout)
    end)
end)

test.describe("found by review", function()
    test("a wait that left by a timeout does not count as watching the task", function()
        local r = program([[
local t = async.spawn({name = "lost"}, function() async.sleep(0.05) error("boom", 0) end)
print(async.timeout(0.01, function() t:wait() end))
async.sleep(0.1)
]])
        assert(r.stderr:find('async: task "lost" failed: boom', 1, true), r.stderr)
    end)

    test("a wait that ends with an error leaves nothing registered", function()
        local ch = async.channel()
        local ok, err = pcall(ch.receive, ch)                 -- a deadlock: nobody sends
        test.eq({ok, tostring(err):find("deadlock", 1, true) ~= nil}, {false, true})
        test.eq({ch:try_send(42)}, {nil, "async: the channel is full", "full"})
    end)

    test("an outer scope's cancellation is not dropped with an inner one's", function()
        local outer = async.scope()
        local t = async.spawn(function()
            return outer:run(function()
                async.timeout(0.01, function() async.shield(function() async.sleep(0.05) end) end)
                async.sleep(1)
                return "went on"
            end)
        end)
        async.sleep(0.02)                                     -- the timeout fired during the shield
        outer:cancel("outer")
        test.eq({t:wait()}, {nil, "async: cancelled: outer", "cancelled"})
    end)

    test("a group that ended takes no more tasks; a second failure is reported", function()
        local saved
        async.group(function(g) saved = g end)
        test.raises(function() saved:spawn(function() end) end, "the group has ended")
        local r = program([[
print(pcall(async.group, function(g)
    g:spawn(function() async.sleep(0.01) error("first", 0) end)
    g:spawn(function() async.sleep(0.01) error("second", 0) end)
end))
]])
        test.eq(r.stdout, "false\tfirst\n")
        assert(r.stderr:find("second", 1, true), r.stderr)
    end)

    test("race without functions, and durations that are not numbers", function()
        test.raises(function() async.race() end, "a function expected")
        test.raises(function() async.timeout(0 / 0, function() end) end, "seconds expected")
        test.raises(function() async.deadline(0 / 0, function() end) end, "a time expected")
        test.raises(function() async.select({{timeout = "1"}}) end, "seconds expected")
        test.raises(function() async.readable(0, 0 / 0) end, "seconds expected")
    end)

    test("an on_exit function that answers an unknown action is an error, reported", function()
        local r = program([[
async.on_exit(function() return "explode" end)
async.spawn(function() async.sleep(10) end)
async.sleep(0)
]])
        assert(r.stderr:find('unknown action "explode"', 1, true), r.stderr)
    end)
end)

test.describe("at the end of the program", function()
    test("by default: the tasks still running are cancelled, with a warning", function()
        local r = program([[
async.spawn({name = "server"}, function()
    local ok, err = pcall(async.sleep, 100)
    print("server cleans up: " .. tostring(err))
end)
async.sleep(0)
print("main done")
]])
        test.eq(r.stdout, "main done\nserver cleans up: cancelled: the program ended\n")
        assert(r.stderr:find("async: 1 task(s) still running at exit, cancelled: server (waiting for sleep 100s)", 1, true),
               r.stderr)
    end)

    test("a task cancelled just before the end finishes without a warning", function()
        local r = program([[
local t = async.spawn(function() async.sleep(10) end)
async.sleep(0)
t:cancel()
]])
        test.eq({r.stderr, r.code}, {"", 0})
    end)

    test("wait, kill and a function of the tasks", function()
        local waited = program([[
async.on_exit({action = "wait"})
async.spawn(function() async.sleep(0.05) print("finished") end)
]])
        test.eq({waited.stdout, waited.stderr}, {"finished\n", ""})
        local killed = program([[
async.on_exit({action = "kill"})
async.spawn(function() async.sleep(10) print("never") end)
async.sleep(0)
]])
        test.eq({killed.stdout, killed.stderr, killed.code}, {"", "", 0})
        local decided = program([[
async.on_exit(function(tasks) print(#tasks, tasks[1].name) return "wait" end)
async.spawn({name = "job"}, function() async.sleep(0.01) print("job done") end)
]])
        test.eq(decided.stdout, "1\tjob\njob done\n")
        local quiet = program([[
async.on_exit({warn = false})
async.spawn(function() async.sleep(10) end)
async.sleep(0)
]])
        test.eq(quiet.stderr, "")
    end)
end)

test.describe("protected calls reuse their coroutines", function()
    test("results, nils, errors, waits inside and nesting, many times over", function()
        local async = require("@std.async")
        async.spawn(function()
            for i = 1, 200 do
                test.eq({pcall(function(a, b) return a, nil, b end, i, "x")}, {true, i, nil, "x"})
                local ok, err = pcall(error, "bad " .. i, 0)
                test.eq({ok, err}, {false, "bad " .. i})
                test.eq({pcall(function() async.sleep(0) return "waited" end)}, {true, "waited"})
                test.eq({pcall(function() return pcall(function() return select("#", nil, nil) end) end)},
                        {true, true, 2})
            end
        end):wait()
    end)

    test("a cancellation reaches a pooled pcall as its error, as with any pcall", function()
        local async = require("@std.async")
        local caught
        async.timeout(0.05, function()
            pcall(function() async.sleep(0) end)          -- a coroutine goes back to the pool
            local ok, err = pcall(function() async.sleep(1) end)
            caught = {ok, async.is_cancelled(err)}
        end)
        test.eq(caught, {false, true})
    end)
end)
