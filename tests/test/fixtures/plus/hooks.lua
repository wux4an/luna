-- Hooks, spies, mocks and fake time; skip and todo. Passes.
local test = require("@std.test")
local time = require("@std.time")

local log = {}
test.before_all(function() log[#log + 1] = "file before_all" end)
test.before_each(function() log[#log + 1] = "file before_each" end)
test.after_each(function() log[#log + 1] = "file after_each" end)

test.describe("group", function()
    test.before_all(function() log[#log + 1] = "group before_all" end)
    test.before_each(function() log[#log + 1] = "group before_each" end)
    test.after_each(function() log[#log + 1] = "group after_each" end)
    test.after_all(function() log[#log + 1] = "group after_all" end)
    test("first", function() log[#log + 1] = "first" end)
    test("second", function() log[#log + 1] = "second" end)
end)

test("hooks ran in order", function()
    test.eq(log, {"file before_all", "group before_all", "file before_each", "group before_each", "first",
                  "group after_each", "file after_each", "file before_each", "group before_each", "second",
                  "group after_each", "file after_each", "group after_all", "file before_each"})
end)

local api = {send = function() return "real" end}
test("spy and mock", function()
    local spy = test.spy(function(x) return x * 2 end)
    local original = test.mock(api, "send", spy)
    test.eq(original(), "real")
    test.eq({api.send(2), api.send(5)}, {4, 10})
    test.eq({spy.calls, spy.args[2][1], spy.args[1].n}, {2, 5, 1})
end)

test("the mock was undone", function()
    test.eq(api.send(), "real")
end)

test("fake time", function()
    local clock = test.fake_time(1000)
    local start = time.monotonic()
    time.sleep(30)
    test.eq({time.now(), math.floor(time.monotonic() - start + 0.5)}, {1030, 30})
    clock:advance(5)
    clock:set(0)
    test.eq({time.now(), math.floor(time.monotonic() - start + 0.5)}, {0, 35})
end)

test("real time is back", function()
    test.ok(time.now() > 1e9)
end)

test.skip("not now", function() error("never runs") end)
test.todo("later")
