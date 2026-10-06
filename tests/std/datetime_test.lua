-- @std.datetime (docs/specs/std-datetime.md): the calendar, arithmetic,
-- zones and DST rules, ISO weeks, parsing and formatting.
local datetime = require("@std.datetime")
local test = require("@std.test")
local time = require("@std.time")

local function at(zone, y, m, d, h, mi, s, extra)
    local fields = {year = y, month = m, day = d, hour = h or 0, minute = mi or 0, second = s or 0}
    for k, v in pairs(extra or {}) do fields[k] = v end
    return datetime.datetime(fields, zone)
end

test.describe("the calendar", function()
    test("agrees with @std.time over the whole range", function()
        local seed = 5
        for _ = 1, 2000 do
            seed = (seed * 1103515245 + 12345) % 2147483648
            local t = seed * 117 - 2147483648 * 30 -- years ~1800 to ~2200
            local ours = datetime.from_timestamp(t)
            local theirs = assert(time.date(t, {utc = true}))
            test.eq({ours.year, ours.month, ours.day, ours.hour, ours.minute, ours.second},
                {theirs.year, theirs.month, theirs.day, theirs.hour, theirs.min, theirs.sec}, t)
        end
    end)

    test("dates, leap years, weekdays, days of the year", function()
        test.eq(tostring(datetime.date(2024, 2, 29)), "2024-02-29")
        test.raises(function() datetime.date(2023, 2, 29) end, "day must be an integer from 1 to 28")
        test.raises(function() datetime.date(0, 1, 1) end, "year must be an integer from 1 to 9999")
        test.eq({datetime.date(2026, 1, 31):weekday()}, {"saturday", 6})
        test.eq({datetime.date(2000, 2, 29):is_leap_year(), datetime.date(1900, 1, 1):is_leap_year()}, {true, false})
        test.eq({datetime.date(2024, 12, 31):day_of_year(), datetime.date(2026, 2, 1):days_in_month()}, {366, 28})
        test.eq(tostring(datetime.date(1, 1, 1)), "0001-01-01")
        test.eq({datetime.date(1, 1, 1):weekday()}, {"monday", 1}, "proleptic Gregorian")
    end)

    test("ISO weeks (the standard's examples)", function()
        local cases = {
            {2005, 1, 1, 2004, 53}, {2005, 1, 2, 2004, 53}, {2005, 12, 31, 2005, 52}, {2007, 1, 1, 2007, 1},
            {2007, 12, 30, 2007, 52}, {2007, 12, 31, 2008, 1}, {2008, 1, 1, 2008, 1}, {2008, 12, 28, 2008, 52},
            {2008, 12, 29, 2009, 1}, {2009, 12, 31, 2009, 53}, {2010, 1, 3, 2009, 53}, {2010, 1, 4, 2010, 1},
        }
        for _, c in ipairs(cases) do
            test.eq({datetime.date(c[1], c[2], c[3]):iso_week()}, {c[4], c[5]}, ("%d-%d-%d"):format(c[1], c[2], c[3]))
        end
    end)
end)

test.describe("arithmetic", function()
    test("months clamp; days keep the wall time; hours are elapsed", function()
        test.eq(tostring(datetime.date(2026, 1, 31):add({months = 1})), "2026-02-28")
        test.eq(tostring(datetime.date(2024, 1, 31):add({months = 1})), "2024-02-29")
        test.eq(tostring(datetime.date(2024, 2, 29):add({years = 1})), "2025-02-28")
        test.eq(tostring(datetime.date(2026, 3, 31):sub({months = 1})), "2026-02-28")
        test.eq(tostring(datetime.date(2026, 12, 31):add({days = 1})), "2027-01-01")
        local before = at("America/New_York", 2026, 3, 7, 12)
        test.eq(tostring(before:add({days = 1})), "2026-03-08T12:00:00-04:00", "a calendar day across DST")
        test.eq(tostring(before:add({hours = 24})), "2026-03-08T13:00:00-04:00", "24 elapsed hours")
        test.eq(tostring(at(nil, 2026, 1, 1, 23, 59, 59):add({seconds = 1})), "2026-01-02T00:00:00")
        test.eq(tostring(at("UTC", 2026, 1, 1):add({nanoseconds = 1500})), "2026-01-01T00:00:00.000001500Z")
        test.raises(function() datetime.date(2026, 1, 1):add({hours = 1}) end, "a date has no time")
        test.raises(function() datetime.date(2026, 1, 1):add({fortnights = 1}) end, "unknown unit")
    end)

    test("diff in calendar and elapsed units", function()
        local a, b = datetime.date(2026, 3, 1), datetime.date(2026, 1, 31)
        test.eq({a:diff(b, "days"), a:diff(b, "weeks"), a:diff(b, "months"), b:diff(a, "days")}, {29, 4, 1, -29})
        test.eq(datetime.date(2026, 3, 31):diff(datetime.date(2026, 1, 31), "months"), 2)
        test.eq(datetime.date(2030, 6, 1):diff(datetime.date(2026, 6, 2), "years"), 3)
        local x, y = at("America/New_York", 2026, 3, 8, 12), at("America/New_York", 2026, 3, 7, 12)
        test.eq({x:diff(y, "hours"), x:diff(y, "days")}, {23, 1}, "23 hours, one calendar day")
        test.raises(function() a:diff(x, "days") end, "diff of a date and a zoned value")
    end)

    test("start_of and end_of", function()
        local v = at("America/Panama", 2026, 10, 7, 14, 3, 5)
        test.eq(tostring(v:start_of("week")), "2026-10-05T00:00:00-05:00")
        test.eq(tostring(v:start_of("month")), "2026-10-01T00:00:00-05:00")
        test.eq(tostring(v:start_of("hour")), "2026-10-07T14:00:00-05:00")
        test.eq(tostring(v:end_of("day")), "2026-10-07T23:59:59.999999999-05:00")
        test.eq(tostring(datetime.date(2026, 2, 10):end_of("month")), "2026-02-28")
        test.eq(tostring(datetime.date(2026, 2, 10):start_of("year")), "2026-01-01")
    end)

    test("comparisons", function()
        local a, b = at("UTC", 2026, 1, 1, 12), at("Asia/Tokyo", 2026, 1, 1, 21)
        test.ok(a == b, "the same instant in two zones")
        test.ok(datetime.date(2026, 1, 1) < datetime.date(2026, 1, 2))
        test.ok(not (datetime.date(2026, 1, 1) == at(nil, 2026, 1, 1)))
        test.raises(function() return datetime.date(2026, 1, 1) < at(nil, 2026, 1, 1) end, "comparison")
    end)
end)

test.describe("zones", function()
    test("known instants in several zones", function()
        local noon = at("UTC", 2026, 7, 1, 12)
        local cases = {
            {"America/New_York", "2026-07-01T08:00:00-04:00", "EDT"},
            {"Europe/Madrid", "2026-07-01T14:00:00+02:00", "CEST"},
            {"Asia/Kolkata", "2026-07-01T17:30:00+05:30", "IST"},
            {"Asia/Kathmandu", "2026-07-01T17:45:00+05:45", "+0545"},
            {"Australia/Lord_Howe", "2026-07-01T22:30:00+10:30", "+1030"},
            {"America/Sao_Paulo", "2026-07-01T09:00:00-03:00", "-03"},
            {"+05:30", "2026-07-01T17:30:00+05:30", "+05:30"},
        }
        for _, c in ipairs(cases) do
            local v = noon:to_zone(c[1])
            test.eq({tostring(v), v.abbr}, {c[2], c[3]}, c[1])
        end
        test.eq(tostring(at("UTC", 2100, 7, 1, 12):to_zone("America/New_York")), "2100-07-01T08:00:00-04:00",
            "after the last transition: the zone's POSIX rule")
        test.eq(tostring(at("UTC", 1900, 1, 1):to_zone("America/Panama")), "1899-12-31T18:40:24-05:19:36", "LMT")
        test.eq(tostring(at("UTC", 2026, 1, 1):to_zone("Australia/Lord_Howe")), "2026-01-01T11:00:00+11:00",
            "a half-hour DST shift")
    end)

    test("DST gaps move forward; overlaps take the first unless fold = 2", function()
        test.eq(tostring(at("America/New_York", 2026, 3, 8, 2, 30)), "2026-03-08T03:30:00-04:00")
        test.eq(tostring(at("America/New_York", 2026, 11, 1, 1, 30)), "2026-11-01T01:30:00-04:00")
        test.eq(tostring(at("America/New_York", 2026, 11, 1, 1, 30, 0, {fold = 2})), "2026-11-01T01:30:00-05:00")
        test.eq(tostring(at("Europe/Madrid", 2026, 3, 29, 2, 30)), "2026-03-29T03:30:00+02:00")
        test.eq(tostring(at("Europe/Madrid", 2026, 10, 25, 2, 30, 0, {fold = 2})), "2026-10-25T02:30:00+01:00")
    end)

    test("names, local, unknown", function()
        local names = datetime.zones()
        test.ok(#names > 500)
        test.ok(names[1] < names[2])
        test.eq(datetime.tzdata_version:match("^%d%d%d%d%a$") ~= nil, true)
        test.eq({select(3, datetime.zone("Mars/Olympus"))}, {"not_found"})
        test.eq(datetime.zone("UTC").name, "UTC")
        local now = datetime.now("UTC")
        test.ok(math.abs(now:timestamp() - time.now()) < 5)
        test.eq(datetime.today("UTC").kind, "date")
    end)
end)

test.describe("parse and format", function()
    test("ISO 8601 and RFC 3339 forms", function()
        test.eq(tostring(datetime.parse("2026-03-08")), "2026-03-08")
        test.eq(tostring(datetime.parse("2026-03-08T09:00")), "2026-03-08T09:00:00")
        test.eq(tostring(datetime.parse("2026-03-08 09:00:00.5")), "2026-03-08T09:00:00.500")
        test.eq(tostring(datetime.parse("2026-03-08T09:00:00Z")), "2026-03-08T09:00:00Z")
        test.eq(tostring(datetime.parse("2026-03-08T09:00:00.123456789-05:00")), "2026-03-08T09:00:00.123456789-05:00")
        test.eq(tostring(datetime.parse("2026-03-08 09:00", {zone = "America/New_York"})), "2026-03-08T09:00:00-04:00")
        test.eq(tostring(datetime.parse("2026-03-08T14:00Z", {zone = "Europe/Madrid"})), "2026-03-08T15:00:00+01:00")
        test.eq(tostring(datetime.parse("09:30:15")), "09:30:15")
        for _, bad in ipairs({"2026-02-30", "2026-13-01", "26-03-08", "2026-03-08T25:00", "2026-03-08T09:00+25:00",
            "2026-03-08x", "09:61", ""}) do
            test.eq(select(3, datetime.parse(bad)), "invalid", bad)
        end
    end)

    test("layouts", function()
        local v = at("America/New_York", 2026, 3, 8, 14, 5, 9, {nanosecond = 123456000})
        test.eq(v:format("%Y-%m-%d %H:%M:%S.%f %Z %z %:z"), "2026-03-08 14:05:09.123456 EDT -0400 -04:00")
        test.eq(v:format("%a %A %b %B %e %I %p %j %u %w %V %G %y %F %T %%"),
            "Sun Sunday Mar March  8 02 PM 067 7 0 10 2026 26 2026-03-08 14:05:09 %")
        test.eq(v:format("%s"), tostring(math.floor(v:timestamp())))
        test.eq(tostring(datetime.parse("08/03/2026", {layout = "%d/%m/%Y"})), "2026-03-08")
        test.eq(tostring(datetime.parse("Mar 8 2026 2:05 PM", {layout = "%b %d %Y %I:%M %p"})), "2026-03-08T14:05:00")
        test.eq(tostring(datetime.parse("2026-03-08 09:00 +0530", {layout = "%Y-%m-%d %H:%M %z"})),
            "2026-03-08T09:00:00+05:30")
        test.eq(select(3, datetime.parse("2026/03/08", {layout = "%Y-%m-%d"})), "invalid")
    end)

    test("bridges and the alias", function()
        test.eq(tostring(datetime.from_timestamp(0)), "1970-01-01T00:00:00Z")
        test.eq(tostring(datetime.from_timestamp(1.5, "Asia/Tokyo")), "1970-01-01T09:00:01.500+09:00")
        test.eq(at("UTC", 2026, 1, 1):timestamp(), 1767225600)
        test.raises(function() at(nil, 2026, 1, 1):timestamp() end, "give it a zone")
        test.eq(tostring(datetime.date(2026, 3, 8):at(datetime.time(9, 0), "UTC")), "2026-03-08T09:00:00Z")
        test.eq(tostring(at(nil, 2026, 3, 8, 9):to_zone("Asia/Tokyo")), "2026-03-08T09:00:00+09:00")
        test.ok(datetime.is(datetime.date(2026, 1, 1)) and not datetime.is({}))
        test.ok(require("std.datetime") == datetime)
    end)
end)
