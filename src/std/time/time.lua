-- @std.time: clocks, sleeping, durations, and calendar dates as text
-- (docs/specs/std-time.md). A mixed module: this file is the API; clocks
-- and the calendar are in the native core (src/std/time/native.c,
-- @std.time.native).
--
-- A time is a number of seconds since the Unix epoch (UTC) with a
-- fraction, like os.time() plus sub-second precision. A duration is a
-- number of seconds.
local core = require("@std.time.native")

---@class std.time
local time = {}

local function check(n, func, value, expected)
    if type(value) ~= expected then
        error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, expected, type(value)), 3)
    end
end

--- Durations, in seconds: `time.sleep(250 * time.millisecond)`.
time.nanosecond = 1e-9
time.microsecond = 1e-6
time.millisecond = 1e-3
time.second = 1
time.minute = 60
time.hour = 3600
--- 86400 seconds; no calendar logic (daylight saving changes are ignored).
time.day = 86400

--- The current time: seconds since the epoch, with a fraction.
---
--- ```lua
--- print(time.now())  --> 1790000000.123456
--- ```
---@return number
function time.now()
    return core.now()
end

--- Seconds from an arbitrary point; never goes backwards. For measuring.
---
--- ```lua
--- local start = time.monotonic()
--- work()
--- print(time.format_duration(time.monotonic() - start))  --> 1.2s
--- ```
---@return number
function time.monotonic()
    return core.monotonic()
end

--- Sleeps at least `seconds` (interrupted sleeps resume). 0 returns at once.
---
--- ```lua
--- time.sleep(0.5)
--- ```
---@param seconds number
---@return true
function time.sleep(seconds)
    check(1, "sleep", seconds, "number")
    if seconds < 0 or seconds ~= seconds then
        error(("time.sleep: invalid duration %s"):format(tostring(seconds)), 2)
    end
    return core.sleep(seconds)
end

-- `value / 10^digits` as text: the whole part and the fraction with its
-- trailing zeros removed ("" when none). `value` is an integer.
local function fraction(value, digits)
    local scale = 10 ^ digits
    local whole = math.floor(value / scale)
    local rest = value - whole * scale
    if rest == 0 then
        return whole, ""
    end
    return whole, "." .. (("%0" .. digits .. "d"):format(rest):gsub("0+$", ""))
end

--- A duration as text, in Go's style: `"1h2m3.5s"`, `"250ms"`, `"1.5µs"`,
--- `"0s"`, with `-` when negative. Exact to the nanosecond.
---
--- ```lua
--- time.format_duration(3723.5)  --> "1h2m3.5s"
--- time.format_duration(0.25)    --> "250ms"
--- ```
---@param seconds number
---@return string
function time.format_duration(seconds)
    check(1, "format_duration", seconds, "number")
    if seconds ~= seconds or seconds == math.huge or seconds == -math.huge then
        error(("time.format_duration: invalid duration %s"):format(tostring(seconds)), 2)
    end
    local ns = math.floor(math.abs(seconds) * 1e9 + 0.5)
    local text
    if ns == 0 then
        return "0s"
    elseif ns < 1e3 then
        text = ("%dns"):format(ns)
    elseif ns < 1e6 then
        local whole, rest = fraction(ns, 3)
        text = ("%d%sµs"):format(whole, rest)
    elseif ns < 1e9 then
        local whole, rest = fraction(ns, 6)
        text = ("%d%sms"):format(whole, rest)
    else
        local whole, rest = fraction(ns, 9)
        text = ("%d%ss"):format(whole % 60, rest)
        local minutes = math.floor(whole / 60)
        if minutes > 0 then
            text = ("%dm"):format(minutes % 60) .. text
            local hours = math.floor(minutes / 60)
            if hours > 0 then
                text = ("%dh"):format(hours) .. text
            end
        end
    end
    return seconds < 0 and "-" .. text or text
end

local UNITS = {
    ns = 1e-9, us = 1e-6, ["\194\181s"] = 1e-6, ["\206\188s"] = 1e-6, -- µs (micro sign), μs (mu)
    ms = 1e-3, s = 1, m = 60, h = 3600,
}

--- Seconds from Go's duration syntax: numbers with a unit (`ns`, `us`/`µs`,
--- `ms`, `s`, `m`, `h`), fractions allowed, combined and signed:
--- `"1h30m"`, `"1.5s"`, `"-2m"`. `"0"` needs no unit.
---
--- ```lua
--- local timeout = assert(time.parse_duration(env.get("TIMEOUT", "30s")))
--- ```
---@param text string
---@return number? seconds
---@return string? err
---@return string? code `invalid`
function time.parse_duration(text)
    check(1, "parse_duration", text, "string")
    local function invalid(why)
        return nil, ("time.parse_duration: %s %q"):format(why, text), "invalid"
    end
    local rest, negative = text, false
    local sign = rest:sub(1, 1)
    if sign == "-" or sign == "+" then
        negative = sign == "-"
        rest = rest:sub(2)
    end
    if rest == "0" then
        return 0
    end
    if rest == "" then
        return invalid("invalid duration")
    end
    local total = 0
    while rest ~= "" do
        local whole, after = rest:match("^(%d*)(.*)$")
        local frac, dot = "", false
        if after:sub(1, 1) == "." then
            dot = true
            frac, after = after:match("^%.(%d*)(.*)$")
        end
        if whole == "" and frac == "" then
            return invalid("invalid duration")
        end
        local unit, next_part = after:match("^([^%d%.]+)(.*)$")
        if not unit then
            return invalid("missing unit in duration")
        end
        local scale = UNITS[unit]
        if not scale then
            return invalid(("unknown unit %q in duration"):format(unit))
        end
        local number = tonumber((whole == "" and "0" or whole) .. (dot and "." .. (frac == "" and "0" or frac) or ""))
        total = total + number * scale
        rest = next_part
    end
    return negative and -total or total
end

return time
