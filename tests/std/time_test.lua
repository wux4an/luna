-- @std.time (docs/specs/std-time.md). Duration cases from Go's time package.
local env = require("@std.env")
local test = require("@std.test")
local time = require("@std.time")

-- 2026-09-30T14:03:05.123456Z, a Wednesday, day 273.
local T = 1790776985.123456

-- Runs fn with the local zone set to `tz` (a POSIX TZ string).
local function in_zone(tz, fn)
    local saved = os.getenv("TZ")
    assert(env.set("TZ", tz))
    local ok, err = pcall(fn)
    if saved then env.set("TZ", saved) else env.unset("TZ") end
    if not ok then
        error(err, 0)
    end
end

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

test.describe("calendar", function()
    test("date in UTC", function()
        test.eq(time.date(0, {utc = true}), {year = 1970, month = 1, day = 1, hour = 0, min = 0, sec = 0,
            usec = 0, wday = 5, yday = 1, isdst = false, offset = 0})
        local d = time.date(T, {utc = true})
        test.eq({d.year, d.month, d.day, d.hour, d.min, d.sec, d.usec, d.wday, d.yday},
            {2026, 9, 30, 14, 3, 5, 123456, 4, 273})
    end)

    test("date before the epoch", function()
        local d = time.date(-1, {utc = true})
        test.eq({d.year, d.month, d.day, d.hour, d.min, d.sec, d.usec}, {1969, 12, 31, 23, 59, 59, 0})
        d = time.date(-0.5, {utc = true})
        test.eq({d.sec, d.usec}, {59, 500000})
    end)

    test("date with a fixed offset, as seconds or text", function()
        local d = time.date(T, {offset = "+05:30"})
        test.eq({d.day, d.hour, d.min, d.offset}, {30, 19, 33, 19800})
        test.eq(time.date(T, {offset = -18000}).hour, 9)
        test.eq(time.date(T, {offset = "-0500"}).hour, 9)
        test.eq(time.date(T, {offset = "Z"}).hour, 14)
    end)

    test("date in the local zone, with daylight saving time", function()
        in_zone("EST5EDT,M3.2.0,M11.1.0", function()
            local winter = time.date(1767268800) -- 2026-01-01T12:00:00Z
            test.eq({winter.hour, winter.offset, winter.isdst}, {7, -18000, false})
            local summer = time.date(1782907200) -- 2026-07-01T12:00:00Z
            test.eq({summer.hour, summer.offset, summer.isdst}, {8, -14400, true})
        end)
    end)

    test("from_date round-trips date", function()
        for _, t in ipairs({0, T, -0.5, 1782907200, -1e9}) do
            test.eq(time.from_date(time.date(t, {utc = true}), {utc = true}), t, tostring(t))
            test.eq(time.from_date(time.date(t, {offset = "+05:30"}), {offset = "+05:30"}), t, tostring(t))
        end
        in_zone("EST5EDT,M3.2.0,M11.1.0", function()
            test.eq(time.from_date(time.date(1782907200)), 1782907200)
            test.eq(time.from_date({year = 2026, month = 1, day = 1, hour = 7}), 1767268800)
        end)
    end)

    test("from_date normalizes out-of-range fields; missing ones are 0", function()
        test.eq(time.from_date({year = 2025, month = 13, day = 1}, {utc = true}),
            time.from_date({year = 2026, month = 1, day = 1}, {utc = true}))
        test.eq(time.date(time.from_date({year = 2026, month = 3, day = 0}, {utc = true}), {utc = true}).day, 28)
        test.eq(time.from_date({year = 1970, month = 1, day = 1, sec = 90, usec = 500000}, {utc = true}), 90.5)
    end)

    test("from_date: invalid fields are invalid", function()
        for _, fields in ipairs({{year = 2026, month = 1}, {year = 2026.5, month = 1, day = 1},
                                 {year = "2026", month = 1, day = 1}}) do
            local value, err, code = time.from_date(fields, {utc = true})
            test.eq({value, code}, {nil, "invalid"})
            test.ok(err:find("^time%.from_date: "), err)
        end
    end)
end)

test.describe("format", function()
    test("RFC 3339 by default: offset, and the fraction only when not zero", function()
        test.eq(time.format(T, nil, {utc = true}), "2026-09-30T14:03:05.123456Z")
        test.eq(time.format(0, nil, {utc = true}), "1970-01-01T00:00:00Z")
        test.eq(time.format(T + 0.376544, nil, {utc = true}), "2026-09-30T14:03:05.5Z")
        test.eq(time.format(T, nil, {offset = "+05:30"}), "2026-09-30T19:33:05.123456+05:30")
        in_zone("EST+5", function()
            test.eq(time.format(math.floor(T)), "2026-09-30T09:03:05-05:00")
        end)
    end)

    test("every directive", function()
        local function f(layout) return time.format(T, layout, {utc = true}) end
        test.eq(f("%Y-%m-%d %H:%M:%S"), "2026-09-30 14:03:05")
        test.eq(f("%F %T"), "2026-09-30 14:03:05")
        test.eq(f("%y|%e|%j|%u|%w"), "26|30|273|3|3")
        test.eq(f("%a %A %b %B"), "Wed Wednesday Sep September")
        test.eq(f("%I %p"), "02 PM")
        test.eq(f("%f %3f %6f"), "123456 123 123456")
        test.eq(f("%s"), "1790776985")
        test.eq(f("%z %:z %Z %%"), "+0000 +00:00 UTC %")
        test.eq(time.format(T, "%z %:z", {offset = -16200}), "-0430 -04:30")
        test.eq(time.format(T - 14 * 3600, "%I %p %e", {utc = true}), "12 AM 30")
        test.eq(time.format(time.from_date({year = 2026, month = 9, day = 3}, {utc = true}), "%e|%d", {utc = true}),
            " 3|03")
        in_zone("EST+5", function()
            test.eq(time.format(T, "%H %Z"), "09 EST")
        end)
    end)

    test("an unknown directive raises", function()
        test.raises(function() time.format(T, "%Q") end, 'time.format: unknown directive "%Q"')
        test.raises(function() time.format(T, "100%") end, "time.format: unknown directive")
    end)
end)

test.describe("parse", function()
    test("RFC 3339 and its relatives", function()
        local cases = {
            {"2026-09-30T14:03:05Z", math.floor(T)},
            {"2026-09-30T14:03:05.123456Z", T},
            {"2026-09-30t14:03:05z", math.floor(T)},
            {"2026-09-30 14:03:05Z", math.floor(T)},
            {"2026-09-30T19:33:05+05:30", math.floor(T)},
            {"2026-09-30T09:03:05-0500", math.floor(T)},
            {"2026-09-30T14:03Z", math.floor(T) - 5},
            {"1979-05-27T00:32:00.999999-07:00", 296638320.999999},
        }
        for _, case in ipairs(cases) do
            test.eq(time.parse(case[1]), case[2], case[1])
        end
    end)

    test("without an offset: local time, unless utc or offset say otherwise", function()
        in_zone("EST+5", function()
            test.eq(time.parse("2026-09-30T09:03:05"), math.floor(T))
            test.eq(time.parse("2026-09-30"), time.parse("2026-09-30T05:00:00Z"))
        end)
        test.eq(time.parse("2026-09-30T14:03:05", nil, {utc = true}), math.floor(T))
        test.eq(time.parse("2026-09-30", nil, {offset = "+05:30"}), time.parse("2026-09-29T18:30:00Z"))
    end)

    test("the forms @std.toml produces", function()
        local toml = require("@std.toml")
        local doc = assert(toml.decode('a = 1979-05-27T07:32:00Z\nb = 1979-05-27T00:32:00.999999-07:00\n'
            .. 'c = 1979-05-27T07:32:00\nd = 1979-05-27\n'))
        test.eq(time.parse(doc.a), 296638320)
        test.eq(time.parse(doc.b), 296638320.999999)
        test.eq(time.parse(doc.c, nil, {utc = true}), 296638320)
        test.eq(time.parse(doc.d, nil, {utc = true}), 296611200)
    end)

    test("format and parse round-trip", function()
        for _, t in ipairs({0, T, -0.5, 1782907200.25}) do
            test.eq(time.parse(time.format(t, nil, {utc = true})), t, tostring(t))
            test.eq(time.parse(time.format(t, nil, {offset = "-03:00"})), t, tostring(t))
        end
    end)

    test("invalid text is invalid, with the position", function()
        local cases = {
            {"", "position 1"}, {"nonsense", "position 1"}, {"2026-13-01", "position 6: month out of range"},
            {"2026-02-30", "position 9: day out of range"}, {"2026-09-30T25:00:00Z", "position 12: hour out of range"},
            {"2026-09-30T14:03:05Zjunk", "position 21: unexpected text"}, {"14:03:05", "position 1"},
            {"2026-09-30T14:60:00Z", "position 15: minute out of range"},
        }
        for _, case in ipairs(cases) do
            local value, err, code = time.parse(case[1])
            test.eq({value, code}, {nil, "invalid"}, case[1])
            test.ok(err:find("^time%.parse: ") and err:find(case[2], 1, true), err)
        end
    end)

    test("with a layout", function()
        test.eq(time.parse("30/09/2026 14:03", "%d/%m/%Y %H:%M", {utc = true}), math.floor(T) - 5)
        test.eq(time.parse("Sep  3 2026", "%b %e %Y", {utc = true}), time.parse("2026-09-03T00:00:00Z"))
        test.eq(time.parse("september 30, 2026", "%B %d, %Y", {utc = true}), time.parse("2026-09-30T00:00:00Z"))
        test.eq(time.parse("2026-09-30 02:03 PM", "%Y-%m-%d %I:%M %p", {utc = true}), math.floor(T) - 5)
        test.eq(time.parse("1790776985", "%s"), math.floor(T))
        test.eq(time.parse("20260930 140305 +0530", "%Y%m%d %H%M%S %z"), math.floor(T) - 19800)
        test.eq(time.parse("26-09-30 14:03:05.5", "%y-%m-%d %H:%M:%S.%f", {utc = true}), math.floor(T) + 0.5)
        test.eq(time.parse("Wed 2026-09-30", "%a %F", {utc = true}), time.parse("2026-09-30T00:00:00Z"))
    end)

    test("with a layout: mismatches are invalid, with the position", function()
        local value, err, code = time.parse("30-09-2026", "%d/%m/%Y")
        test.eq({value, code}, {nil, "invalid"})
        test.ok(err:find("position 3", 1, true), err)
        test.eq(select(3, time.parse("Foo 3 2026", "%b %e %Y")), "invalid")
        test.eq(select(3, time.parse("2026", "%Y-%m")), "invalid")
        test.raises(function() time.parse("x", "%Q") end, "unknown directive")
    end)
end)

test("programming errors raise; the alias", function()
    test.raises(function() time.date("now") end, "bad argument #1 to 'date'")
    test.raises(function() time.date(T, {offset = "+5"}) end, "invalid offset")
    test.raises(function() time.date(T, {zone = "UTC"}) end, "unknown option")
    test.raises(function() time.format(T, 42) end, "bad argument #2 to 'format'")
    test.raises(function() time.sleep(-1) end, "time.sleep")
    test.raises(function() time.sleep("1") end, "bad argument #1 to 'sleep'")
    test.raises(function() time.format_duration(nil) end, "bad argument #1 to 'format_duration'")
    test.raises(function() time.parse_duration(5) end, "bad argument #1 to 'parse_duration'")
    test.ok(require("std.time") == time)
end)
