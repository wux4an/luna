-- Reads clocks, sleeps, measures durations, and formats and parses dates and
-- times as text. It adds what `os.time` and `os.date` lack: sub-second precision,
-- a monotonic clock, durations and RFC 3339.
--
-- A time is a number of seconds since the Unix epoch (UTC), with a fraction. A
-- duration is a number of seconds too: `250 * time.millisecond` is `0.25`. Text
-- is the same on every target and in English, whatever the locale. Times before
-- 1970 are negative numbers. Leap seconds are not represented.
--
-- # Examples
--
-- ```lua
-- local time = require("@std.time")
-- local t = assert(time.parse("2026-09-30T19:03:05Z"))
-- t --> 1790794985
-- time.format(t, "%d %b %Y %H:%M", {utc = true}) --> "30 Sep 2026 19:03"
-- time.format_duration(time.minute + 1.5) --> "1m1.5s"
-- ```
--
-- # Topics
--
-- ## Clocks
-- - [`now`]
-- - [`monotonic`]
-- - [`sleep`]
--
-- ## Durations
-- - [`nanosecond`]
-- - [`microsecond`]
-- - [`millisecond`]
-- - [`second`]
-- - [`minute`]
-- - [`hour`]
-- - [`day`]
-- - [`format_duration`]
-- - [`parse_duration`]
--
-- ## Calendar
-- - [`date`]
-- - [`from_date`]
-- - [`std.time.date`]
--
-- ## Text
-- - [`format`]
-- - [`parse`]

-- (Developer note: the native core is src/std/time/native.c (@std.time.native);
-- the spec is internals/specs/std-time.md.)
local core = require("@std.time.native")

---@class std.time
local time = {}

local function check(n, func, value, expected)
  if type(value) ~= expected then
    error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, expected, type(value)), 3)
  end
end

--- One nanosecond, in seconds.
time.nanosecond = 1e-9
--- One microsecond, in seconds.
time.microsecond = 1e-6
--- One millisecond, in seconds: `250 * time.millisecond` is a quarter second.
time.millisecond = 1e-3
--- One second: `1`.
time.second = 1
--- One minute, in seconds: `60`.
time.minute = 60
--- One hour, in seconds: `3600`.
time.hour = 3600
--- One day, in seconds: `86400`. There is no calendar logic: daylight saving changes are ignored.
time.day = 86400

--- Returns the current time: seconds since the epoch, with a fraction.
---
--- # Examples
---
--- ```lua
--- type(time.now()) --> "number"
--- ```
---@return number now the current time, in seconds since the epoch
function time.now()
  return core.now()
end

--- Returns the seconds from an arbitrary point. It never goes backwards, so use it to measure.
---
--- # Examples
---
--- ```lua
--- local start = time.monotonic()
--- time.sleep(0.01)
--- time.monotonic() >= start --> true
--- ```
---@return number seconds the seconds from an arbitrary point
function time.monotonic()
  return core.monotonic()
end

--- Sleeps for at least `seconds`. An interrupted sleep resumes; `0` returns at once.
---
--- # Examples
---
--- ```lua
--- time.sleep(0) --> true
--- time.sleep(0.01) --> true
--- ```
---
--- # Notes
---
--- - With [`@std.async`] loaded, the sleep lets other tasks run. Without it, the program sleeps.
---
--- # Raises
---
--- Raises if `seconds` is negative, or is not a number.
---
--- ```lua should-raise
--- time.sleep(-1)
--- ```
---@param seconds number the time to sleep, in seconds
---@return true ok always `true`, after the sleep
function time.sleep(seconds)
  check(1, "sleep", seconds, "number")
  if seconds < 0 or seconds ~= seconds then
    error(("time.sleep: invalid duration %s"):format(tostring(seconds)), 2)
  end
  -- Never required here: a program without tasks links nothing more.
  local async = package.loaded["@std.async"]
  if async then
    async.sleep(seconds)
    return true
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

--- Returns a duration as text, from hours down to nanoseconds, such as `"1h2m3.5s"`.
---
--- Durations shorter than a second use `ms`, `µs` or `ns`. A negative duration
--- starts with `-`. The text is exact to the nanosecond.
---
--- # Examples
---
--- ```lua
--- time.format_duration(3723.5) --> "1h2m3.5s"
--- time.format_duration(0.25) --> "250ms"
--- ```
---
--- A negative duration keeps its sign:
---
--- ```lua
--- time.format_duration(-1.5) --> "-1.5s"
--- ```
---
--- # Raises
---
--- Raises if `seconds` is not a number, or is infinite or NaN.
---
--- ```lua should-raise
--- time.format_duration(math.huge)
--- ```
---@param seconds number the duration, in seconds
---@return string text the duration, such as `"1h2m3.5s"`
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
  ns = 1e-9,
  us = 1e-6,
  ["\194\181s"] = 1e-6,
  ["\206\188s"] = 1e-6, -- µs (micro sign), μs (mu)
  ms = 1e-3,
  s = 1,
  m = 60,
  h = 3600,
}

--- Returns the seconds of a duration written with units, such as `"1h30m"`.
---
--- The units are `ns`, `us` (or `µs`), `ms`, `s`, `m` and `h`. A number may have a
--- fraction, units may be combined, and a sign is allowed. `"0"` needs no unit.
---
--- # Examples
---
--- ```lua
--- time.parse_duration("1h30m") --> 5400
--- time.parse_duration("1.5s") --> 1.5
--- time.parse_duration("-2m") --> -120
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the text is not a duration, or it has a unit that is not known.
---
--- ```lua
--- local seconds, message, code = time.parse_duration("10d")
--- code --> "invalid"
--- ```
---@param text string the duration, such as `"1h30m"`
---@return number? seconds the duration, in seconds
---@return string? message why it is not a duration
---@return string? code a stable code (see Errors)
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

-- --- Zones ------------------------------------------------------------------------

local ZONE_OPTIONS = { utc = true, offset = true }

-- "+05:30", "-0500", "Z" or seconds -> seconds east of UTC | nil
local function parse_offset(offset)
  if offset == "Z" or offset == "z" then
    return 0
  end
  if type(offset) == "number" then
    if offset % 1 == 0 and math.abs(offset) < 86400 then
      return offset
    end
    return nil
  end
  if type(offset) ~= "string" then
    return nil
  end
  local sign, hours, minutes = offset:match("^([+-])(%d%d):?(%d%d)$")
  if not sign or tonumber(hours) > 23 or tonumber(minutes) > 59 then
    return nil
  end
  local seconds = tonumber(hours) * 3600 + tonumber(minutes) * 60
  return sign == "-" and -seconds or seconds
end

-- opts -> "utc" | "local" | "offset", seconds. Raises on invalid options.
local function zone_of(func, opts)
  if opts == nil then
    return "local", 0
  end
  if type(opts) ~= "table" then
    error(("%s: options must be a table"):format(func), 3)
  end
  for key in pairs(opts) do
    if not ZONE_OPTIONS[key] then
      error(("%s: unknown option %q"):format(func, tostring(key)), 3)
    end
  end
  if opts.utc and opts.offset ~= nil then
    error(("%s: utc and offset cannot be used together"):format(func), 3)
  end
  if opts.utc then
    return "utc", 0
  end
  if opts.offset ~= nil then
    local seconds = parse_offset(opts.offset)
    if not seconds then
      error(("%s: invalid offset %s (\"+05:30\", \"Z\" or seconds)"):format(func, tostring(opts.offset)), 3)
    end
    return "offset", seconds
  end
  return "local", 0
end

-- "+05:30" (separator ":"), "+0530" (""), or "Z" for 0 when `z`.
local function offset_text(seconds, separator, z)
  if z and seconds == 0 then
    return "Z"
  end
  local sign = seconds < 0 and "-" or "+"
  local a = math.abs(seconds)
  return ("%s%02d%s%02d"):format(sign, math.floor(a / 3600), separator, math.floor(a % 3600 / 60))
end

-- --- Calendar ---------------------------------------------------------------------

--- The calendar fields of a time, as [`date`] returns them.
---
--- # Examples
---
--- ```lua
--- local d = time.date(1790794985, {utc = true})
--- d.year --> 2026
--- d.wday --> 4
--- ```
---@class std.time.date
---@field year integer the year, such as `2026`
---@field month integer the month, from 1 to 12
---@field day integer the day of the month, from 1 to 31
---@field hour integer the hour, from 0 to 23
---@field min integer the minute, from 0 to 59
---@field sec integer the second, from 0 to 59
---@field usec integer the microseconds, from 0 to 999999
---@field wday integer the day of the week, from 1 (Sunday) to 7 (Saturday), as `os.date("*t")` counts it
---@field yday integer the day of the year, from 1 to 366
---@field isdst boolean whether daylight saving time applies; only the local zone has it
---@field offset integer the seconds that the zone is east of UTC

--- The options of [`date`], [`from_date`], [`format`] and [`parse`].
---@class std.time.zone_options
---@field utc? boolean UTC instead of the local zone; not with `offset`; default `false`
---@field offset? string|integer a fixed offset from UTC, such as `"+05:30"`, `"Z"` or seconds east; not with `utc`; the local zone when nil

--- Returns the calendar fields of a time: `os.date("*t")`'s fields, plus `usec` and `offset`.
---
--- The default zone is the local one. See [`std.time.date`] for the fields.
---
--- # Examples
---
--- ```lua
--- local d = time.date(1790794985, {utc = true})
--- d.year --> 2026
--- d.month --> 9
--- d.day --> 30
--- d.yday --> 273
--- ```
---
--- A fixed offset shows the same moment in another zone:
---
--- ```lua
--- local d = time.date(1790794985, {offset = "+05:30"})
--- d.day --> 1
--- d.hour --> 0
--- d.min --> 33
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `t` is out of the range that the calendar supports.
---@param t number the time, in seconds since the epoch
---@param opts? std.time.zone_options the zone
---@return std.time.date? date the calendar fields
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function time.date(t, opts)
  check(1, "date", t, "number")
  local zone, offset = zone_of("time.date", opts)
  local fields, err, code = core.breakdown(t, zone, offset)
  if not fields then
    return nil, err, code
  end
  return fields
end

local DATE_FIELDS = { "year", "month", "day", "hour", "min", "sec", "usec" }

--- Returns the time of calendar fields: the inverse of [`date`].
---
--- `year`, `month` and `day` are required. `hour`, `min`, `sec` and `usec` default
--- to 0. Out-of-range values are normalized, as `mktime` does: a month of 13 is
--- January of the next year.
---
--- # Examples
---
--- ```lua
--- time.from_date({year = 2026, month = 9, day = 30, hour = 19, min = 3, sec = 5}, {utc = true}) --> 1790794985
--- ```
---
--- Out-of-range values are normalized:
---
--- ```lua
--- local t = time.from_date({year = 2026, month = 13, day = 1}, {utc = true})
--- time.date(t, {utc = true}).year --> 2027
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: a required field is missing, a field is not a whole number, or the time is out of the range that the calendar supports.
---
--- ```lua
--- local t, message, code = time.from_date({year = 2026, month = 9}, {utc = true})
--- code --> "invalid"
--- ```
---@param fields {year: integer, month: integer, day: integer, hour?: integer, min?: integer, sec?: integer, usec?: integer} the calendar fields, as [`std.time.date`] names them
---@param opts? std.time.zone_options the zone, as in [`date`]
---@return number? t the time, in seconds since the epoch
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function time.from_date(fields, opts)
  check(1, "from_date", fields, "table")
  local zone, offset = zone_of("time.from_date", opts)
  local values = {}
  for i, name in ipairs(DATE_FIELDS) do
    local value = fields[name]
    if value == nil and i > 3 then
      value = 0
    end
    if type(value) ~= "number" or value % 1 ~= 0 then
      return nil, ("time.from_date: %s must be a whole number (got %s)"):format(name, tostring(value)), "invalid"
    end
    values[i] = value
  end
  return core.compose(values[1], values[2], values[3], values[4], values[5], values[6], values[7] / 1e6,
    zone, offset)
end

-- --- Text ---------------------------------------------------------------------------

local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September",
  "October", "November", "December" }
local DAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

-- The directive at `i` of `layout` ("%Y", "%:z", "%3f"...) and the index
-- after it; nil when unknown.
local function directive_at(layout, i)
  local c = layout:sub(i + 1, i + 1)
  if c == ":" and layout:sub(i + 2, i + 2) == "z" then
    return ":z", i + 3
  end
  if (c == "3" or c == "6") and layout:sub(i + 2, i + 2) == "f" then
    return c .. "f", i + 3
  end
  if c ~= "" and ("YmdHMSyejabABpIuwZzsfFT%"):find(c, 1, true) then
    return c, i + 2
  end
  return nil
end

local function fraction_text(usec)
  if usec == 0 then
    return ""
  end
  return "." .. (("%06d"):format(usec):gsub("0+$", ""))
end

local FORMAT = {
  Y = function(d) return ("%04d"):format(d.year) end,
  m = function(d) return ("%02d"):format(d.month) end,
  d = function(d) return ("%02d"):format(d.day) end,
  H = function(d) return ("%02d"):format(d.hour) end,
  M = function(d) return ("%02d"):format(d.min) end,
  S = function(d) return ("%02d"):format(d.sec) end,
  y = function(d) return ("%02d"):format(d.year % 100) end,
  e = function(d) return ("%2d"):format(d.day) end,
  j = function(d) return ("%03d"):format(d.yday) end,
  a = function(d) return DAYS[d.wday]:sub(1, 3) end,
  A = function(d) return DAYS[d.wday] end,
  b = function(d) return MONTHS[d.month]:sub(1, 3) end,
  B = function(d) return MONTHS[d.month] end,
  p = function(d) return d.hour < 12 and "AM" or "PM" end,
  I = function(d) return ("%02d"):format(d.hour % 12 == 0 and 12 or d.hour % 12) end,
  u = function(d) return tostring((d.wday + 5) % 7 + 1) end,
  w = function(d) return tostring(d.wday - 1) end,
  Z = function(d, zone) return zone or offset_text(d.offset, ":", false) end,
  z = function(d) return offset_text(d.offset, "", false) end,
  [":z"] = function(d) return offset_text(d.offset, ":", false) end,
  s = function(_, _, t) return ("%d"):format(math.floor(t)) end,
  f = function(d) return ("%06d"):format(d.usec) end,
  ["6f"] = function(d) return ("%06d"):format(d.usec) end,
  ["3f"] = function(d) return ("%03d"):format(math.floor(d.usec / 1000)) end,
  F = function(d) return ("%04d-%02d-%02d"):format(d.year, d.month, d.day) end,
  T = function(d) return ("%02d:%02d:%02d"):format(d.hour, d.min, d.sec) end,
  ["%"] = function() return "%" end,
}

--- Returns a time as text.
---
--- Without a layout, the text is RFC 3339: the offset (`Z` in UTC) and the fraction
--- when it is not zero. A layout uses strftime directives: `%Y %m %d %H %M %S %y %e
--- %j %a %A %b %B %p %I %u %w %Z %z %:z %s %F %T %%`, and `%f` (microseconds), `%3f`
--- and `%6f`. The names are English, whatever the locale.
---
--- # Examples
---
--- ```lua
--- time.format(1790794985, nil, {utc = true}) --> "2026-09-30T19:03:05Z"
--- time.format(1790794985, "%d %b %Y", {utc = true}) --> "30 Sep 2026"
--- ```
---
--- The weekday and the day of the year come from the date:
---
--- ```lua
--- time.format(1790794985, "%A %j", {utc = true}) --> "Wednesday 273"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `t` is out of the range that the calendar supports.
---
--- # Raises
---
--- Raises if the layout has a directive that is not known.
---
--- ```lua should-raise
--- time.format(0, "%Q", {utc = true})
--- ```
---@param t number the time, in seconds since the epoch
---@param layout? string the strftime layout; RFC 3339 by default
---@param opts? std.time.zone_options the zone, as in [`date`]
---@return string? text the time as text
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function time.format(t, layout, opts)
  check(1, "format", t, "number")
  if layout ~= nil then
    check(2, "format", layout, "string")
  end
  local zone, offset = zone_of("time.format", opts)
  local d, zone_name, code = core.breakdown(t, zone, offset)
  if not d then
    return nil, zone_name, code
  end
  if layout == nil then
    return ("%04d-%02d-%02dT%02d:%02d:%02d%s%s"):format(d.year, d.month, d.day, d.hour, d.min, d.sec,
      fraction_text(d.usec), offset_text(d.offset, ":", true))
  end
  local out, i = {}, 1
  while i <= #layout do
    local percent = layout:find("%", i, true)
    if not percent then
      out[#out + 1] = layout:sub(i)
      break
    end
    out[#out + 1] = layout:sub(i, percent - 1)
    local name, next_i = directive_at(layout, percent)
    if not name then
      error(("time.format: unknown directive %q"):format(layout:sub(percent, percent + 1)), 2)
    end
    out[#out + 1] = FORMAT[name](d, zone_name, t)
    i = next_i
  end
  return table.concat(out)
end

local function days_in_month(year, month)
  local days = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
  if month == 2 and (year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)) then
    return 29
  end
  return days[month]
end

-- A cursor over `text` for the parsers: every failure names its position.
local function reader(text)
  local r = { pos = 1 }
  function r.fail(why, at)
    error({ position = at or r.pos, message = why }, 0)
  end

  function r.digits(count, what)
    local s = text:sub(r.pos, r.pos + count - 1)
    if #s ~= count or not s:match("^%d+$") then
      r.fail("expected " .. what)
    end
    r.pos = r.pos + count
    return tonumber(s)
  end

  function r.char(set)
    local c = text:sub(r.pos, r.pos)
    if c ~= "" and set:find(c, 1, true) then
      r.pos = r.pos + 1
      return c
    end
    return nil
  end

  function r.expect(c, what)
    if text:sub(r.pos, r.pos) ~= c then
      r.fail("expected " .. what)
    end
    r.pos = r.pos + 1
  end

  function r.fraction()
    local digits = text:match("^%d+", r.pos)
    if not digits or #digits > 9 then
      r.fail("expected 1 to 9 digits of fraction")
    end
    r.pos = r.pos + #digits
    return tonumber("0." .. digits)
  end

  function r.offset()
    if r.char("Zz") then
      return 0
    end
    local at = r.pos
    local sign = r.char("+-")
    if not sign then
      r.fail("expected an offset (Z or +hh:mm)")
    end
    local hours = r.digits(2, "offset hours")
    r.char(":")
    local minutes = r.digits(2, "offset minutes")
    if hours > 23 or minutes > 59 then
      r.fail("offset out of range", at)
    end
    local seconds = hours * 3600 + minutes * 60
    return sign == "-" and -seconds or seconds
  end

  function r.rest()
    return text:sub(r.pos)
  end

  return r
end

local function check_ranges(r, v, where)
  if v.month < 1 or v.month > 12 then
    r.fail("month out of range", where.month)
  end
  if v.day < 1 or v.day > days_in_month(v.year, v.month) then
    r.fail("day out of range", where.day)
  end
  if v.hour > 23 then
    r.fail("hour out of range", where.hour)
  end
  if v.min > 59 then
    r.fail("minute out of range", where.min)
  end
  if v.sec > 59 then
    r.fail("second out of range", where.sec)
  end
end

-- RFC 3339 and its relatives: a date, then optionally a time (T, t or a
-- space; seconds and their fraction optional) and an offset.
local function parse_rfc3339(r)
  local v = { hour = 0, min = 0, sec = 0, fraction = 0 }
  local where = {}
  v.year = r.digits(4, "a year (YYYY-MM-DD)")
  r.expect("-", "'-'")
  where.month = r.pos
  v.month = r.digits(2, "a month")
  r.expect("-", "'-'")
  where.day = r.pos
  v.day = r.digits(2, "a day")
  if r.char("Tt ") then
    where.hour = r.pos
    v.hour = r.digits(2, "an hour")
    r.expect(":", "':'")
    where.min = r.pos
    v.min = r.digits(2, "minutes")
    if r.char(":") then
      where.sec = r.pos
      v.sec = r.digits(2, "seconds")
      if r.char(".") then
        v.fraction = r.fraction()
      end
    end
    if r.rest() ~= "" then
      v.offset = r.offset()
    end
  end
  if r.rest() ~= "" then
    r.fail("unexpected text")
  end
  check_ranges(r, v, where)
  return v
end

-- The index in `names` of the full or three-letter name at the cursor,
-- case-insensitive (full names first: "May" and "March" start alike).
local function name_at(r, text, names)
  local lower = text:sub(r.pos):lower()
  for _, abbreviated in ipairs({ false, true }) do
    for i, name in ipairs(names) do
      local candidate = (abbreviated and name:sub(1, 3) or name):lower()
      if lower:sub(1, #candidate) == candidate then
        r.pos = r.pos + #candidate
        return i
      end
    end
  end
  return nil
end

-- A layout of strftime directives, matched exactly against the text.
local function parse_layout(r, text, layout)
  layout = layout:gsub("%%F", "%%Y-%%m-%%d"):gsub("%%T", "%%H:%%M:%%S")
  local v = { year = 1970, month = 1, day = 1, hour = 0, min = 0, sec = 0, fraction = 0 }
  local where = {}
  local pm
  local i = 1
  while i <= #layout do
    local c = layout:sub(i, i)
    if c ~= "%" then
      if text:sub(r.pos, r.pos) ~= c then
        r.fail(r.rest() == "" and "the text ends too early" or ("expected %q"):format(c))
      end
      r.pos = r.pos + 1
      i = i + 1
    else
      local name, next_i = directive_at(layout, i) -- checked by time.parse
      local at = r.pos
      if name == "Y" then
        v.year = r.digits(4, "a year")
      elseif name == "m" then
        where.month = at; v.month = r.digits(2, "a month")
      elseif name == "d" then
        where.day = at; v.day = r.digits(2, "a day")
      elseif name == "e" then
        where.day = at
        if r.char(" ") then v.day = r.digits(1, "a day") else v.day = r.digits(2, "a day") end
      elseif name == "H" then
        where.hour = at; v.hour = r.digits(2, "an hour")
      elseif name == "I" then
        where.hour = at
        v.hour = r.digits(2, "an hour (01-12)")
        if v.hour < 1 or v.hour > 12 then r.fail("hour out of range", at) end
      elseif name == "M" then
        where.min = at; v.min = r.digits(2, "minutes")
      elseif name == "S" then
        where.sec = at; v.sec = r.digits(2, "seconds")
      elseif name == "y" then
        local yy = r.digits(2, "a two-digit year")
        v.year = yy < 69 and 2000 + yy or 1900 + yy
      elseif name == "j" then
        v.yday = r.digits(3, "a day of the year")
        if v.yday < 1 or v.yday > 366 then r.fail("day of the year out of range", at) end
      elseif name == "f" then
        v.fraction = r.fraction()
      elseif name == "3f" then
        v.fraction = r.digits(3, "3 digits of milliseconds") / 1e3
      elseif name == "6f" then
        v.fraction = r.digits(6, "6 digits of microseconds") / 1e6
      elseif name == "b" or name == "B" then
        v.month = name_at(r, text, MONTHS) or r.fail("expected a month name")
      elseif name == "a" or name == "A" then
        local _ = name_at(r, text, DAYS) or r.fail("expected a weekday name")
      elseif name == "p" then
        local word = text:sub(r.pos, r.pos + 1):upper()
        if word ~= "AM" and word ~= "PM" then r.fail("expected AM or PM") end
        pm = word == "PM"
        r.pos = r.pos + 2
      elseif name == "z" or name == ":z" then
        v.offset = r.offset()
      elseif name == "Z" then
        local word = text:match("^%a+", r.pos)
        if word ~= "UTC" and word ~= "GMT" and word ~= "Z" then r.fail("unknown zone name") end
        r.pos = r.pos + #word
        v.offset = 0
      elseif name == "s" then
        local digits = text:match("^%-?%d+", r.pos) or r.fail("expected seconds since the epoch")
        r.pos = r.pos + #digits
        v.epoch = tonumber(digits)
      else -- "%"
        r.expect("%", "'%'")
      end
      i = next_i
    end
  end
  if r.rest() ~= "" then
    r.fail("unexpected text")
  end
  if pm ~= nil then
    v.hour = v.hour % 12 + (pm and 12 or 0)
  end
  if v.yday then
    v.month, v.day = 1, v.yday
  else
    check_ranges(r, v, where)
  end
  return v
end

--- Returns the time that `text` names.
---
--- Without a layout, it accepts RFC 3339 and its common forms: a `T`, `t` or a space
--- between the date and the time; seconds and their fraction are optional; `Z` or
--- `+hh:mm` is the offset; a date alone is midnight. A layout takes the directives
--- of [`format`], except `%u` and `%w`, and the text must match it exactly. Text
--- without an offset is in the zone of `opts`, the local one by default.
---
--- # Examples
---
--- ```lua
--- time.parse("2026-09-30T19:03:05Z") --> 1790794985
--- time.parse("2026-09-30T19:03:05.5Z") --> 1790794985.5
--- ```
---
--- With a layout:
---
--- ```lua
--- time.parse("30/09/2026", "%d/%m/%Y", {utc = true}) --> 1790726400
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the text does not match the form or the layout, or a field is out of range. The message names the position that failed.
---
--- ```lua
--- local t, message, code = time.parse("2026-13-01T00:00:00Z")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if the layout has a directive that is not known, or `%u` or `%w`.
---
--- ```lua should-raise
--- time.parse("2026", "%Q")
--- ```
---@param text string the text to parse
---@param layout? string the strftime layout; RFC 3339 by default
---@param opts? std.time.zone_options the zone of text without an offset, as in [`date`]
---@return number? t the time, in seconds since the epoch
---@return string? message why it failed; names the position that failed
---@return string? code a stable code (see Errors)
function time.parse(text, layout, opts)
  check(1, "parse", text, "string")
  if layout ~= nil then
    check(2, "parse", layout, "string")
  end
  local zone, offset = zone_of("time.parse", opts)
  if layout then
    -- A bad layout is a programming error, raised at the caller.
    local i = layout:find("%", 1, true)
    while i do
      local name, next_i = directive_at(layout, i)
      if not name or name == "u" or name == "w" then
        error(("time.parse: %s directive %q"):format(name and "unsupported" or "unknown",
          layout:sub(i, i + 1)), 2)
      end
      i = layout:find("%", next_i, true)
    end
  end
  local r = reader(text)
  local ok, v = pcall(layout and parse_layout or parse_rfc3339, r, text, layout)
  if not ok then
    if type(v) == "table" then
      return nil, ("time.parse: %q: position %d: %s"):format(text, v.position, v.message), "invalid"
    end
    error(v, 0)
  end
  if v.epoch then
    return v.epoch + v.fraction
  end
  if v.offset then
    zone, offset = "offset", v.offset
  end
  local t, err, code = core.compose(v.year, v.month, v.day, v.hour, v.min, v.sec, v.fraction, zone, offset)
  if not t then
    return nil, (tostring(err):gsub("^time%.from_date", "time.parse")), code
  end
  return t
end

return time
