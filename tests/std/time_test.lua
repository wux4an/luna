-- @std.time (docs/specs/std-time.md). Duration cases from Go's time package.
local test = require("@std.test")
local time = require("@std.time")

local function near(got, want, tolerance, label)
    test.ok(type(got) == "number" and math.abs(got - want) <= (tolerance or 1e-12),
        ("%s: expected %.17g, got %s"):format(label or "value", want, tostring(got)))
end

test.describe("clocks", function()
    test("now is os.time with a fraction", function()
        local now = time.now()
        test.eq(type(now), "number")
        test.ok(math.abs(now - os.time()) < 2, "close to os.time()")
    end)

    test("monotonic never goes backwards", function()
        local last = time.monotonic()
        for _ = 1, 1000 do
            local current = time.monotonic()
            test.ok(current >= last, "not decreasing")
            last = current
        end
    end)

    test("sleep lasts at least what was asked", function()
        local start = time.monotonic()
        test.eq(time.sleep(0.05), true)
        test.ok(time.monotonic() - start >= 0.05, "slept long enough")
        start = time.monotonic()
        test.eq(time.sleep(0), true)
        test.ok(time.monotonic() - start < 0.05, "0 returns at once")
    end)

    test("constants", function()
        test.eq({time.second, time.minute, time.hour, time.day}, {1, 60, 3600, 86400})
        near(time.millisecond, 1e-3)
        near(time.microsecond, 1e-6)
        near(time.nanosecond, 1e-9)
        near(250 * time.millisecond, 0.25)
    end)
end)

test("format_duration: Go's style", function()
    local cases = {
        {0, "0s"}, {1e-9, "1ns"}, {1.1e-6, "1.1µs"}, {2.2e-3, "2.2ms"}, {3.3, "3.3s"},
        {4 * 60 + 5, "4m5s"}, {4 * 60 + 5.001, "4m5.001s"}, {5 * 3600 + 6 * 60 + 7.001, "5h6m7.001s"},
        {8 * 60 + 0.000000001, "8m0.000000001s"}, {-1e-9, "-1ns"}, {3600, "1h0m0s"}, {0.25, "250ms"},
        {-90, "-1m30s"}, {0.2501, "250.1ms"}, {86400 * 2, "48h0m0s"},
    }
    for _, case in ipairs(cases) do
        test.eq(time.format_duration(case[1]), case[2], tostring(case[1]))
    end
end)

test("parse_duration: Go's forms", function()
    local cases = {
        {"0", 0}, {"5s", 5}, {"30s", 30}, {"1478s", 1478}, {"-5s", -5}, {"+5s", 5}, {"-0", 0},
        {"5.6s", 5.6}, {"5.s", 5}, {".5s", 0.5}, {"1.0s", 1}, {"1.004s", 1.004}, {"100.00100s", 100.001},
        {"10ns", 1e-8}, {"11us", 11e-6}, {"12µs", 12e-6}, {"12μs", 12e-6}, {"13ms", 0.013}, {"14s", 14},
        {"15m", 900}, {"16h", 57600}, {"3h30m", 12600}, {"10.5s4m", 250.5}, {"-2m3.4s", -123.4},
        {"1h2m3s4ms5us6ns", 3723.004005006}, {"39h9m14.425s", 39 * 3600 + 9 * 60 + 14.425},
    }
    for _, case in ipairs(cases) do
        near(time.parse_duration(case[1]), case[2], 1e-9, case[1])
    end
end)

test("parse_duration: invalid text is invalid", function()
    for _, text in ipairs({"", "3", "-", "s", ".", "-.", ".s", "+.s", "1d", "1.5.2s", "5s ", " 5s", "1h-2m"}) do
        local value, err, code = time.parse_duration(text)
        test.eq({value, code}, {nil, "invalid"}, text)
        test.ok(err:find("^time%.parse_duration: "), err)
    end
end)

test("durations round-trip", function()
    for _, d in ipairs({0, 1e-9, 0.25, 1.5, 61, 3600, 3723.004005006, -42.5}) do
        near(time.parse_duration(time.format_duration(d)), d, 1e-9, tostring(d))
    end
end)

test("programming errors raise; the alias", function()
    test.raises(function() time.sleep(-1) end, "time.sleep")
    test.raises(function() time.sleep("1") end, "bad argument #1 to 'sleep'")
    test.raises(function() time.format_duration(nil) end, "bad argument #1 to 'format_duration'")
    test.raises(function() time.parse_duration(5) end, "bad argument #1 to 'parse_duration'")
    test.ok(require("std.time") == time)
end)
