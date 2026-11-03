-- Calendar dates and times, computed the same way on every machine.
--
-- A value is a date (no time), a local date-time (no zone) or a date-time in a
-- zone. Zones come from IANA's tzdata, which is embedded in the program, so the
-- system's zone files are used only to name the local zone. Arithmetic understands
-- months and daylight saving time. [`from_timestamp`] and `timestamp` convert to and
-- from the seconds of [`@std.time`].
--
-- Years run from 1 to 9999, in the proleptic Gregorian calendar. Nanoseconds are exact.
--
-- # Examples
--
-- ```lua
-- local datetime = require("@std.datetime")
-- local meeting = datetime.datetime({year = 2026, month = 3, day = 8, hour = 9}, "America/New_York")
-- meeting:format("%Y-%m-%d %H:%M %Z") --> "2026-03-08 09:00 EDT"
-- meeting:to_zone("Europe/Madrid"):format() --> "2026-03-08T14:00:00+01:00"
-- datetime.date(2026, 1, 31):add({months = 1}):format() --> "2026-02-28"
-- ```
--
-- # Topics
--
-- ## Making values
-- - [`date`]
-- - [`time`]
-- - [`datetime`]
-- - [`from_timestamp`]
-- - [`now`]
-- - [`today`]
-- - [`parse`]
--
-- ## Zones
-- - [`zone`]
-- - [`zones`]
-- - [`tzdata_version`]
--
-- ## Checking values
-- - [`is`]
--
-- ## Types
-- - [`std.datetime.value`]
-- - [`std.datetime.time`]
-- - [`std.datetime.zone`]

-- (Developer note: the calendar is Lua, from Howard Hinnant's algorithms; the core
-- @std.datetime.native reads the TZif data. The spec is internals/specs/std-datetime.md.)
local core = require("@std.datetime.native")
local env = require("@std.env")
local time = require("@std.time")

---@class std.datetime
local datetime = {}

local floor = math.floor

local function idiv(a, b) return floor(a / b) end

-- --- the calendar ---------------------------------------------------------------

local function days_from_civil(y, m, d)
  y = m <= 2 and y - 1 or y
  local era = idiv(y, 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = idiv(153 * mp + 2, 5) + d - 1
  local doe = yoe * 365 + idiv(yoe, 4) - idiv(yoe, 100) + doy
  return era * 146097 + doe - 719468
end

local function civil_from_days(z)
  z = z + 719468
  local era = idiv(z, 146097)
  local doe = z - era * 146097
  local yoe = idiv(doe - idiv(doe, 1460) + idiv(doe, 36524) - idiv(doe, 146096), 365)
  local y = yoe + era * 400
  local doy = doe - (365 * yoe + idiv(yoe, 4) - idiv(yoe, 100))
  local mp = idiv(5 * doy + 2, 153)
  local d = doy - idiv(153 * mp + 2, 5) + 1
  local m = mp < 10 and mp + 3 or mp - 9
  if m <= 2 then y = y + 1 end
  return y, m, d
end

local function is_leap(y)
  return y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)
end

local MONTH_DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

local function days_in_month(y, m)
  if m == 2 and is_leap(y) then return 29 end
  return MONTH_DAYS[m]
end

-- 1 = Monday … 7 = Sunday (1970-01-01, day 0, was a Thursday).
local function iso_weekday(days) return (days + 3) % 7 + 1 end

local WEEKDAYS = { "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday" }
local MONTHS = { "january", "february", "march", "april", "may", "june", "july", "august", "september",
  "october", "november", "december" }

-- --- zones ----------------------------------------------------------------------------

--- A time zone: its name and its offsets over time.
---
--- # Examples
---
--- ```lua
--- local madrid = datetime.zone("Europe/Madrid")
--- tostring(madrid) --> "Europe/Madrid"
--- ```
---@class std.datetime.zone
---@field name string the zone's name, such as `"Europe/Madrid"`
---@field package fixed integer? a fixed offset, seconds east of UTC
---@field package abbr string? the fixed offset's abbreviation
---@field package data table? the zone's TZif transitions (times, types, infos)
---@field package posix table? its POSIX TZ rule, after the last transition
local Zone = {}
Zone.__index = Zone

--- Returns the zone's name, such as `Europe/Madrid`.
---
--- # Examples
---
--- ```lua
--- tostring(datetime.zone("Europe/Madrid")) --> "Europe/Madrid"
--- ```
Zone.__tostring = function(z) return z.name end

-- POSIX TZ strings (the footer of TZif data, or TZ): "EST5EDT,M3.2.0,M11.1.0".
local function parse_posix(s)
  local pos = 1
  local function name()
    local quoted = s:match("^<([^>]*)>", pos)
    if quoted then
      pos = pos + #quoted + 2
      return quoted
    end
    local plain = s:match("^%a%a%a+", pos)
    if plain then pos = pos + #plain end
    return plain
  end
  local function hms(allow_sign)
    local sign = 1
    local c = s:sub(pos, pos)
    if c == "+" or c == "-" then
      if not allow_sign then return nil end
      sign, pos = c == "-" and -1 or 1, pos + 1
    end
    local h = s:match("^%d+", pos)
    if not h then return nil end
    pos = pos + #h
    local total = tonumber(h) * 3600
    local m = s:match("^:(%d+)", pos)
    if m then
      pos = pos + #m + 1
      total = total + tonumber(m) * 60
      local sec = s:match("^:(%d+)", pos)
      if sec then
        pos = pos + #sec + 1
        total = total + tonumber(sec)
      end
    end
    return sign * total
  end
  local function rule()
    local r
    local j = s:match("^J(%d+)", pos)
    if j then
      r, pos = { kind = "J", n = tonumber(j) }, pos + #j + 1
    else
      local m, w, d = s:match("^M(%d+)%.(%d+)%.(%d+)", pos)
      if m then
        r = { kind = "M", m = tonumber(m), w = tonumber(w), d = tonumber(d) }
        pos = pos + #("M" .. m .. "." .. w .. "." .. d)
      else
        local n = s:match("^%d+", pos)
        if not n then return nil end
        r, pos = { kind = "N", n = tonumber(n) }, pos + #n
      end
    end
    r.time = 7200
    if s:sub(pos, pos) == "/" then
      pos = pos + 1
      r.time = hms(true)
      if not r.time then return nil end
    end
    return r
  end
  local z = {}
  z.std = name()
  if not z.std then return nil end
  local off = hms(true)
  if not off then return nil end
  z.std_offset = -off
  if pos > #s then return z end
  z.dst = name()
  if not z.dst then return nil end
  z.dst_offset = z.std_offset + 3600
  local c = s:sub(pos, pos)
  if c ~= "," and c ~= "" then
    local d = hms(true)
    if not d then return nil end
    z.dst_offset = -d
  end
  if s:sub(pos, pos) ~= "," then
    -- no rules: the US rules of POSIX's default
    z.start = { kind = "M", m = 3, w = 2, d = 0, time = 7200 }
    z.finish = { kind = "M", m = 11, w = 1, d = 0, time = 7200 }
    return z
  end
  pos = pos + 1
  z.start = rule()
  if not z.start or s:sub(pos, pos) ~= "," then return nil end
  pos = pos + 1
  z.finish = rule()
  if not z.finish or pos <= #s then return nil end
  return z
end

-- The day (days since the epoch) a POSIX rule names in `year`.
local function rule_day(r, year)
  if r.kind == "J" then -- 1..365, February 29 never counted
    local d = r.n
    if is_leap(year) and d >= 60 then d = d + 1 end
    return days_from_civil(year, 1, 1) + d - 1
  elseif r.kind == "N" then -- 0..365
    return days_from_civil(year, 1, 1) + r.n
  end
  -- Mm.w.d: day d (0 = Sunday) of week w (5 = the last) of month m
  local first = days_from_civil(year, r.m, 1)
  local weekday_of_first = (first + 4) % 7 -- 0 = Sunday
  local day = first + (r.d - weekday_of_first) % 7 + (r.w - 1) * 7
  local last = first + days_in_month(year, r.m) - 1
  while day > last do day = day - 7 end
  return day
end

-- Offset, abbreviation and DST flag of a POSIX rule at UTC time t.
local function posix_at(p, t)
  if not p.dst then return p.std_offset, p.std, false end
  local year = civil_from_days(idiv(t + p.std_offset, 86400))
  for _, y in ipairs({ year - 1, year, year + 1 }) do
    local start = rule_day(p.start, y) * 86400 + p.start.time - p.std_offset
    local finish = rule_day(p.finish, y) * 86400 + p.finish.time - p.dst_offset
    if start < finish then
      if t >= start and t < finish then return p.dst_offset, p.dst, true end
    elseif t >= start or t < finish then
      if y == year then return p.dst_offset, p.dst, true end
    end
  end
  return p.std_offset, p.std, false
end

-- Offset (seconds east of UTC), abbreviation and DST flag at UTC time t.
--- Returns the offset, abbreviation and daylight saving flag at a UTC time.
---
--- The offset is in seconds east of UTC.
---
--- # Examples
---
--- ```lua
--- local offset, abbr, dst = datetime.zone("Europe/Madrid"):at(1790794985)
--- offset --> 7200
--- abbr --> "CEST"
--- dst --> true
--- ```
---@param t number the UTC time, in seconds since the epoch
---@return integer offset seconds east of UTC
---@return string abbr the abbreviation, such as `"CEST"`
---@return boolean dst whether daylight saving time applies
function Zone:at(t)
  if self.fixed then return self.fixed, self.abbr, false end
  if self.posix and not self.data then return posix_at(self.posix, t) end
  local times, types, infos = self.data.times, self.data.types, self.data.infos
  local n = #times
  if n == 0 or t < times[1] then
    if n == 0 and self.posix then return posix_at(self.posix, t) end
    local info = infos[1]
    return info.offset, info.abbr, info.dst
  end
  if t >= times[n] and self.posix then return posix_at(self.posix, t) end
  local lo, hi = 1, n
  while lo < hi do
    local mid = floor((lo + hi + 1) / 2)
    if times[mid] <= t then lo = mid else hi = mid - 1 end
  end
  local info = infos[types[lo]]
  return info.offset, info.abbr, info.dst
end

-- The UTC time of a local (wall) time: in a gap, moved forward by the gap;
-- in an overlap, the first occurrence (fold 1) or the second (fold 2).
--- Returns the UTC seconds of a wall-clock time in the zone.
---
--- `local_secs` counts the wall-clock time as if it were UTC. A time in a gap moves
--- forward by the gap. A time that occurs twice gives its first occurrence, or its
--- second with `fold = 2`.
---
--- # Examples
---
--- ```lua
--- datetime.zone("America/New_York"):utc_of(1790776985) --> 1790791385
--- ```
---@param local_secs number the wall-clock time, counted as seconds since the epoch
---@param fold? integer `2` for the second occurrence of a time that occurs twice; `1` by default
---@return number utc the UTC time, in seconds since the epoch
function Zone:utc_of(local_secs, fold)
  if self.fixed then return local_secs - self.fixed end
  local before = self:at(local_secs - 86400)
  local after = self:at(local_secs + 86400)
  local found = {}
  for _, offset in ipairs({ before, after }) do
    local t = local_secs - offset
    if self:at(t) == offset and found[#found] ~= t then found[#found + 1] = t end
  end
  table.sort(found)
  if #found == 0 then return local_secs - before end -- a gap
  return found[(fold == 2 and #found > 1) and 2 or 1]
end

local zones = setmetatable({}, { __mode = "v" })

---@return std.datetime.zone
local function fixed_zone(seconds, name)
  return setmetatable({ name = name, fixed = seconds, abbr = name }, Zone)
end

local function offset_text(seconds, colon)
  local sign = seconds < 0 and "-" or "+"
  seconds = math.abs(seconds)
  local h, m, s = idiv(seconds, 3600), idiv(seconds % 3600, 60), seconds % 60
  local text = ("%s%02d%s%02d"):format(sign, h, colon and ":" or "", m)
  if s ~= 0 then text = text .. ("%s%02d"):format(colon and ":" or "", s) end
  return text
end

local function parse_offset(s)
  local sign, h, m = s:match("^([%+%-])(%d%d):?(%d%d)$")
  if not sign then
    sign, h = s:match("^([%+%-])(%d%d)$")
    m = "00"
  end
  if not sign then return nil end
  h, m = tonumber(h), tonumber(m)
  if h > 23 or m > 59 then return nil end
  local seconds = (h * 3600 + m * 60) * (sign == "-" and -1 or 1)
  return seconds
end

---@return std.datetime.zone?
local function named_zone(name)
  local z = zones[name]
  if z then return z end
  local data = core.zone(name)
  if not data then return nil end
  z = setmetatable({ name = name, data = data, posix = data.footer ~= "" and parse_posix(data.footer) or nil }, Zone)
  zones[name] = z
  return z
end

local UTC = fixed_zone(0, "UTC")

-- The system's zone: TZ, else /etc/localtime's name, else UTC.
---@return std.datetime.zone
local function local_zone()
  local tz = env.get("TZ")
  if tz ~= nil then
    tz = tz:gsub("^:", "")
    if tz == "" then return UTC end
    local name = tz:match("zoneinfo/(.+)$") or tz
    local z = named_zone(name)
    if z then return z end
    local p = parse_posix(tz)
    if p then return setmetatable({ name = tz, posix = p }, Zone) end
    return UTC
  end
  local name = core.local_name()
  return name and named_zone(name) or UTC
end

--- Returns a zone: `"UTC"`, `"local"`, an IANA name, or a fixed offset.
---
--- `"local"` is the zone of `TZ`, or else of the system. A fixed offset is written
--- as `"+05:30"`. An unknown name gives `nil`, a message and `not_found`.
---
--- # Examples
---
--- ```lua
--- local madrid = assert(datetime.zone("Europe/Madrid"))
--- madrid.name --> "Europe/Madrid"
--- datetime.zone("+05:30").name --> "+05:30"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the name is not an IANA zone, or a known zone name.
---
--- ```lua
--- local zone, message, code = datetime.zone("Mars/Base")
--- code --> "not_found"
--- ```
---@param name string|std.datetime.zone the zone's name, or a zone that is returned as it is
---@return std.datetime.zone? zone the zone
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function datetime.zone(name)
  if getmetatable(name) == Zone then return name --[[@as std.datetime.zone]] end
  if type(name) ~= "string" then
    error(("bad argument #1 to 'zone' (string expected, got %s)"):format(type(name)), 2)
  end
  if name == "UTC" or name == "Z" then return UTC end
  if name == "local" then return (local_zone()) end
  local seconds = parse_offset(name)
  if seconds then return (fixed_zone(seconds, offset_text(seconds, true))) end
  local z = named_zone(name)
  if not z then return nil, ("datetime.zone: unknown zone %q"):format(name), "not_found" end
  return z
end

--- Returns every zone name of the embedded tzdata, sorted.
---
--- # Examples
---
--- ```lua
--- local found = false
--- for _, name in ipairs(datetime.zones()) do
---   if name == "Europe/Madrid" then found = true end
--- end
--- found --> true
--- ```
---@return string[] names the zone names, sorted
function datetime.zones()
  return core.names()
end

--- The version of the embedded tzdata, such as `"2026e"`.
datetime.tzdata_version = core.tzdata_version

local function zone_arg(z, n, func)
  if z == nil then return nil end
  local zone, err = datetime.zone(z)
  if not zone then error(("%s: %s"):format(func, err), 3) end
  return zone
end

-- --- values ---------------------------------------------------------------------

--- A date, a local date-time or a date-time in a zone.
---
--- The fields are computed when read. `kind` tells which of the three the value is.
---
--- # Examples
---
--- ```lua
--- local meeting = datetime.datetime({year = 2026, month = 3, day = 8, hour = 9}, "America/New_York")
--- meeting.hour --> 9
--- meeting:format() --> "2026-03-08T09:00:00-04:00"
--- ```
---@class std.datetime.value
---@field kind "date"|"local"|"zoned" which kind of value this is
---@field year integer the year, from 1 to 9999
---@field month integer the month, from 1 to 12
---@field day integer the day of the month
---@field hour integer the hour, from 0 to 23
---@field minute integer the minute, from 0 to 59
---@field second integer the second, from 0 to 59
---@field nanosecond integer the nanosecond of the second, from 0 to 999999999
---@field offset? integer seconds east of UTC; zoned values only
---@field zone? std.datetime.zone the zone; zoned values only
---@field abbr? string the zone's abbreviation at that time; zoned values only
---@field package days integer days since the epoch (date)
---@field package secs integer local seconds since the epoch (local)
---@field package utc integer UTC seconds since the epoch (zoned)
---@field package ns integer nanoseconds of the second
local Value = {}

local FIELDS = {
  year = true,
  month = true,
  day = true,
  hour = true,
  minute = true,
  second = true,
  nanosecond = true,
  offset = true,
  abbr = true,
}

-- Fields are computed when read: a value stores days (dates), local
-- seconds (local) or UTC seconds and a zone (zoned), plus nanoseconds.
local function fields_of(v)
  local f = rawget(v, "_fields")
  if f then return f end
  local secs
  if v.kind == "date" then
    secs = v.days * 86400
  elseif v.kind == "local" then
    secs = v.secs
  else
    local offset, abbr = v.zone:at(v.utc)
    secs = v.utc + offset
    f = { offset = offset, abbr = abbr }
  end
  f = f or {}
  local days = idiv(secs, 86400)
  local rest = secs - days * 86400
  f.year, f.month, f.day = civil_from_days(days)
  f.hour, f.minute, f.second = idiv(rest, 3600), idiv(rest % 3600, 60), rest % 60
  f.nanosecond = v.ns or 0
  f.days, f.local_secs = days, secs
  rawset(v, "_fields", f)
  return f
end

Value.__index = function(v, key)
  if FIELDS[key] then return fields_of(v)[key] end
  return Value[key]
end

local function make(kind, t)
  t.kind = kind
  return setmetatable(t, Value)
end

local function check_int(value, lo, hi, what, func)
  if type(value) ~= "number" or value ~= floor(value) or value < lo or value > hi then
    error(("%s: %s must be an integer from %d to %d"):format(func, what, lo, hi), 3)
  end
end

local function check_date(y, m, d, func)
  check_int(y, 1, 9999, "year", func)
  check_int(m, 1, 12, "month", func)
  check_int(d, 1, days_in_month(y, m), "day", func)
end

--- Returns a calendar date, which has no time.
---
--- # Examples
---
--- ```lua
--- local d = datetime.date(2026, 1, 31)
--- d:format() --> "2026-01-31"
--- ```
---
--- # Raises
---
--- Raises if the day does not exist in the month.
---
--- ```lua should-raise
--- datetime.date(2026, 2, 30)
--- ```
---@param year integer the year, from 1 to 9999
---@param month integer the month, from 1 to 12
---@param day integer the day of the month
---@return std.datetime.value date the date
function datetime.date(year, month, day)
  check_date(year, month, day, "datetime.date")
  return make("date", { days = days_from_civil(year, month, day) })
end

-- A local or zoned value from local seconds.
local function from_local(secs, ns, zone, fold)
  if zone then return make("zoned", { utc = zone:utc_of(secs, fold), ns = ns, zone = zone }) end
  return make("local", { secs = secs, ns = ns })
end

--- Returns a date and time: in a zone, when `zone` is given, or else local (floating).
---
--- `fields` has `year`, `month` and `day`, which are required, and the optional `hour`,
--- `minute`, `second`, `nanosecond` and `fold`. `fold = 2` picks the second occurrence
--- of a local time that occurs twice in the zone.
---
--- # Examples
---
--- ```lua
--- local meeting = datetime.datetime({year = 2026, month = 3, day = 8, hour = 9}, "America/New_York")
--- meeting:format() --> "2026-03-08T09:00:00-04:00"
--- ```
---
--- A time in a gap moves forward by the gap, and `fold` picks the second of two
--- equal times:
---
--- ```lua
--- datetime.datetime({year = 2026, month = 3, day = 8, hour = 2, minute = 30}, "America/New_York"):format() --> "2026-03-08T03:30:00-04:00"
--- datetime.datetime({year = 2026, month = 11, day = 1, hour = 1, minute = 30, fold = 2}, "America/New_York"):format() --> "2026-11-01T01:30:00-05:00"
--- ```
---
--- # Raises
---
--- Raises if a field is out of range, or `zone` is not a zone.
---
--- ```lua should-raise
--- datetime.datetime({year = 2026, month = 13, day = 1}, "UTC")
--- ```
---@param fields {year: integer, month: integer, day: integer, hour?: integer, minute?: integer, second?: integer, nanosecond?: integer, fold?: integer} the fields listed in the description
---@param zone? string|std.datetime.zone the zone; without one, the value is local
---@return std.datetime.value value the date and time
function datetime.datetime(fields, zone)
  if type(fields) ~= "table" then error("bad argument #1 to 'datetime' (table expected)", 2) end
  local f = "datetime.datetime"
  check_date(fields.year, fields.month, fields.day, f)
  local h, mi, s, ns = fields.hour or 0, fields.minute or 0, fields.second or 0, fields.nanosecond or 0
  check_int(h, 0, 23, "hour", f)
  check_int(mi, 0, 59, "minute", f)
  check_int(s, 0, 59, "second", f)
  check_int(ns, 0, 999999999, "nanosecond", f)
  local secs = days_from_civil(fields.year, fields.month, fields.day) * 86400 + h * 3600 + mi * 60 + s
  return from_local(secs, ns, zone_arg(zone, 2, f), fields.fold)
end

--- Returns a time of day, with no date.
---
--- # Examples
---
--- ```lua
--- datetime.time(9, 30):format() --> "09:30:00"
--- datetime.time(9, 30, 5, 250000000):format() --> "09:30:05.250"
--- ```
---@param hour integer the hour, from 0 to 23
---@param minute integer the minute, from 0 to 59
---@param second? integer the second, from 0 to 59; 0 by default
---@param nanosecond? integer the nanosecond, from 0 to 999999999; 0 by default
---@return std.datetime.time time the time of day
function datetime.time(hour, minute, second, nanosecond)
  local f = "datetime.time"
  check_int(hour, 0, 23, "hour", f)
  check_int(minute, 0, 59, "minute", f)
  check_int(second or 0, 0, 59, "second", f)
  check_int(nanosecond or 0, 0, 999999999, "nanosecond", f)
  return setmetatable({ hour = hour, minute = minute, second = second or 0, nanosecond = nanosecond or 0 },
    datetime._Time)
end

--- A time of day: an hour, a minute, a second and a nanosecond.
---
--- # Examples
---
--- ```lua
--- local t = datetime.time(9, 30, 5, 250000000)
--- t.hour --> 9
--- t:format() --> "09:30:05.250"
--- ```
---@class std.datetime.time
---@field hour integer the hour, from 0 to 23
---@field minute integer the minute, from 0 to 59
---@field second integer the second, from 0 to 59
---@field nanosecond integer the nanosecond of the second, from 0 to 999999999
local Time = {}
Time.__index = Time
datetime._Time = Time

local function fraction(ns)
  if ns == 0 then return "" end
  local text = ("%09d"):format(ns)
  if text:sub(4) == "000000" then return "." .. text:sub(1, 3) end
  if text:sub(7) == "000" then return "." .. text:sub(1, 6) end
  return "." .. text
end

--- Returns the time as text: `hh:mm:ss`, with a fraction of a second when it is not zero.
---
--- # Examples
---
--- ```lua
--- datetime.time(9, 30):format() --> "09:30:00"
--- tostring(datetime.time(9, 30, 5, 250000000)) --> "09:30:05.250"
--- ```
function Time:format()
  return ("%02d:%02d:%02d%s"):format(self.hour, self.minute, self.second, fraction(self.nanosecond))
end

--- Returns the time as text, as [`format`] writes it.
---
--- # Examples
---
--- ```lua
--- tostring(datetime.time(9, 30, 5, 250000000)) --> "09:30:05.250"
--- ```
Time.__tostring = Time.format

--- Returns `true` if two times are the same time of day, to the nanosecond.
---
--- # Examples
---
--- ```lua
--- datetime.time(9, 30) == datetime.time(9, 30) --> true
--- datetime.time(9, 30) == datetime.time(9, 31) --> false
--- ```
Time.__eq = function(a, b)
  return a.hour == b.hour and a.minute == b.minute and a.second == b.second and a.nanosecond == b.nanosecond
end

--- Returns the date and time of `t` seconds since the epoch, in a zone.
---
--- The zone is UTC by default. `t` may have a fraction, which is kept to the nanosecond.
---
--- # Examples
---
--- ```lua
--- datetime.from_timestamp(0):format() --> "1970-01-01T00:00:00Z"
--- datetime.from_timestamp(1790794985, "America/New_York"):format() --> "2026-09-30T15:03:05-04:00"
--- ```
---@param t number the time, in seconds since the epoch
---@param zone? string|std.datetime.zone the zone; UTC by default
---@return std.datetime.value value the date and time in the zone
function datetime.from_timestamp(t, zone)
  if type(t) ~= "number" or t ~= t or t == math.huge or t == -math.huge then
    error("bad argument #1 to 'from_timestamp' (finite number expected)", 2)
  end
  local secs = floor(t)
  local ns = floor((t - secs) * 1e9 + 0.5)
  if ns >= 1e9 then secs, ns = secs + 1, ns - 1e9 end
  return make("zoned", { utc = secs, ns = ns, zone = zone_arg(zone, 2, "datetime.from_timestamp") or UTC })
end

--- Returns the current date and time, in a zone.
---
--- The zone is `"local"` by default. See [`zone`].
---
--- # Examples
---
--- ```lua
--- datetime.now("UTC").kind --> "zoned"
--- ```
---@param zone? string|std.datetime.zone the zone; `"local"` by default
---@return std.datetime.value value the current date and time
function datetime.now(zone)
  return datetime.from_timestamp(time.now(), zone_arg(zone or "local", 1, "datetime.now"))
end

--- Returns today's date, in a zone.
---
--- The zone is `"local"` by default. See [`zone`].
---
--- # Examples
---
--- ```lua
--- datetime.today("UTC").kind --> "date"
--- ```
---@param zone? string|std.datetime.zone the zone; `"local"` by default
---@return std.datetime.value value today's date
function datetime.today(zone)
  local now = datetime.now(zone)
  return make("date", { days = fields_of(now).days })
end

-- --- methods ----------------------------------------------------------------------

local function same_kind(a, b, func)
  if getmetatable(b) ~= Value then error(("datetime: %s needs another date or time"):format(func), 3) end
  if a.kind ~= b.kind then
    error(("datetime: %s of a %s and a %s value"):format(func, a.kind, b.kind), 3)
  end
end

-- The value's position on its own line: days for dates, local seconds for
-- local values, UTC seconds for zoned ones (plus nanoseconds).
local function instant(v)
  if v.kind == "date" then return v.days * 86400, 0 end
  if v.kind == "local" then return v.secs, v.ns end
  return v.utc, v.ns
end

--- Returns `true` if two dates or times are of the same kind and name the same moment.
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 3, 8) == datetime.date(2026, 3, 8) --> true
--- datetime.date(2026, 3, 8) == datetime.date(2026, 3, 9) --> false
--- ```
Value.__eq = function(a, b)
  if a.kind ~= b.kind then return false end
  local sa, na = instant(a)
  local sb, nb = instant(b)
  return sa == sb and na == nb
end

--- Returns `true` if `a` is earlier than `b`.
---
--- # Raises
---
--- Raises if `a` and `b` are not of the same kind, such as a date and a time.
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 3, 7) < datetime.date(2026, 3, 8) --> true
--- ```
Value.__lt = function(a, b)
  same_kind(a, b, "comparison")
  local sa, na = instant(a)
  local sb, nb = instant(b)
  return sa < sb or (sa == sb and na < nb)
end

--- Returns `true` if `a` is not later than `b`.
---
--- # Raises
---
--- Raises if `a` and `b` are not of the same kind, as `<` does.
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 3, 8) <= datetime.date(2026, 3, 8) --> true
--- ```
Value.__le = function(a, b) return not Value.__lt(b, a) end

-- A new value of `v`'s kind at local seconds `secs` (and `ns`).
local function at_local(v, secs, ns, fold)
  if v.kind == "date" then return make("date", { days = idiv(secs, 86400) }) end
  if v.kind == "local" then return make("local", { secs = secs, ns = ns }) end
  return make("zoned", { utc = v.zone:utc_of(secs, fold), ns = ns, zone = v.zone })
end

local UNITS = {
  years = true,
  months = true,
  weeks = true,
  days = true,
  hours = true,
  minutes = true,
  seconds = true,
  nanoseconds = true,
}

--- Returns the value moved by an amount.
---
--- `years` and `months` move on the calendar, and clamp the day to the last day of the
--- month. `weeks` and `days` keep the wall time. `hours`, `minutes`, `seconds` and
--- `nanoseconds` add elapsed time.
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 1, 31):add({months = 1}):format() --> "2026-02-28"
--- datetime.from_timestamp(0, "UTC"):add({hours = 25}):format() --> "1970-01-02T01:00:00Z"
--- ```
---@param amount {years?: integer, months?: integer, weeks?: integer, days?: integer, hours?: number, minutes?: number, seconds?: number, nanoseconds?: integer} the amounts to add
---@return std.datetime.value value the moved value
function Value:add(amount)
  if type(amount) ~= "table" then error("bad argument #1 to 'add' (table expected)", 2) end
  for k, n in pairs(amount) do
    if not UNITS[k] then error(("datetime: unknown unit %q"):format(tostring(k)), 2) end
    if type(n) ~= "number" or n ~= floor(n) then
      error(("datetime: %s must be an integer"):format(k), 2)
    end
  end
  local f = fields_of(self)
  local v = self
  local months = (amount.years or 0) * 12 + (amount.months or 0)
  local days = (amount.weeks or 0) * 7 + (amount.days or 0)
  if months ~= 0 or days ~= 0 then
    local total = f.year * 12 + (f.month - 1) + months
    local y, m = idiv(total, 12), total % 12 + 1
    if y < 1 or y > 9999 then error("datetime: the result is outside years 1 to 9999", 2) end
    local d = math.min(f.day, days_in_month(y, m))
    local secs = (days_from_civil(y, m, d) + days) * 86400 + f.local_secs - f.days * 86400
    v = at_local(self, secs, f.nanosecond)
  end
  local elapsed = (amount.hours or 0) * 3600 + (amount.minutes or 0) * 60 + (amount.seconds or 0)
  local ns = amount.nanoseconds or 0
  if elapsed ~= 0 or ns ~= 0 then
    if v.kind == "date" then error("datetime: a date has no time: add days or more", 2) end
    local s, n = instant(v)
    n = n + ns
    s = s + elapsed + idiv(n, 1e9)
    n = n % 1e9
    if v.kind == "local" then
      v = make("local", { secs = s, ns = n })
    else
      v = make("zoned", { utc = s, ns = n, zone = v.zone })
    end
  end
  return v
end

--- Returns the value moved back by an amount: [`add`] with every amount negated.
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 3, 1):sub({days = 1}):format() --> "2026-02-28"
--- ```
---@param amount table the amounts to subtract, as in [`add`]
---@return std.datetime.value value the moved value
function Value:sub(amount)
  if type(amount) ~= "table" then error("bad argument #1 to 'sub' (table expected)", 2) end
  local negated = {}
  for k, n in pairs(amount) do negated[k] = -n end
  return self:add(negated)
end

local SECONDS = { hours = 3600, minutes = 60, seconds = 1 }

--- Returns the difference `self - other` in a unit.
---
--- `years`, `months`, `weeks` and `days` count whole calendar units of wall time, and
--- `hours`, `minutes` and `seconds` count elapsed time, with fractions. Both values
--- must be of the same kind.
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 3, 1):diff(datetime.date(2026, 1, 31), "days") --> 29
--- ```
---@param other std.datetime.value the value to subtract
---@param unit "years"|"months"|"weeks"|"days"|"hours"|"minutes"|"seconds" the unit of the result
---@return number amount the difference, in `unit`
function Value:diff(other, unit)
  same_kind(self, other, "diff")
  local function trunc(x) return x < 0 and -floor(-x) or floor(x) end
  if SECONDS[unit] then
    local sa, na = instant(self)
    local sb, nb = instant(other)
    return ((sa - sb) + (na - nb) / 1e9) / SECONDS[unit]
  end
  local a, b = fields_of(self), fields_of(other)
  local la = a.local_secs + a.nanosecond / 1e9
  local lb = b.local_secs + b.nanosecond / 1e9
  if unit == "days" then return trunc((la - lb) / 86400) end
  if unit == "weeks" then return trunc((la - lb) / (7 * 86400)) end
  if unit ~= "months" and unit ~= "years" then error(("datetime: unknown unit %q"):format(tostring(unit)), 2) end
  local months = (a.year * 12 + a.month) - (b.year * 12 + b.month)
  local rest_a = la - a.days * 86400 + a.day * 86400
  local rest_b = lb - b.days * 86400 + b.day * 86400
  if months > 0 and rest_a < rest_b then
    months = months - 1
  elseif months < 0 and rest_a > rest_b then
    months = months + 1
  end
  if unit == "years" then return trunc(months / 12) end
  return months
end

local STARTS = { year = true, month = true, week = true, day = true, hour = true, minute = true, second = true }

--- Returns the first instant of the unit that holds the value. The units are `year`, `month`,
--- `week`, `day`, `hour`, `minute` and `second`.
---
--- A week starts on Monday.
---
--- # Examples
---
--- ```lua
--- datetime.datetime({year = 2026, month = 9, day = 30, hour = 19, minute = 3}, "UTC"):start_of("month"):format() --> "2026-09-01T00:00:00Z"
--- ```
---@param unit "year"|"month"|"week"|"day"|"hour"|"minute"|"second" the unit that holds the value
---@return std.datetime.value value the first instant of the unit
function Value:start_of(unit)
  if not STARTS[unit] then error(("datetime: unknown unit %q"):format(tostring(unit)), 2) end
  local f = fields_of(self)
  local days
  if unit == "year" then
    days = days_from_civil(f.year, 1, 1)
  elseif unit == "month" then
    days = days_from_civil(f.year, f.month, 1)
  elseif unit == "week" then
    days = f.days - (iso_weekday(f.days) - 1)
  else
    days = f.days
  end
  local secs = days * 86400
  if unit == "hour" then
    secs = secs + f.hour * 3600
  elseif unit == "minute" then
    secs = secs + f.hour * 3600 + f.minute * 60
  elseif unit == "second" then
    secs = f.local_secs
  end
  return at_local(self, secs, 0)
end

local NEXT = {
  year = { years = 1 },
  month = { months = 1 },
  week = { weeks = 1 },
  day = { days = 1 },
  hour = { hours = 1 },
  minute = { minutes = 1 },
  second = { seconds = 1 },
}

--- Returns the last instant of the unit that holds the value. The units are the same as for
--- [`start_of`].
---
--- For a date, it is the last day of that unit.
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 2, 10):end_of("month"):format() --> "2026-02-28"
--- ```
---@param unit "year"|"month"|"week"|"day"|"hour"|"minute"|"second" the unit that holds the value
---@return std.datetime.value value the last instant of the unit
function Value:end_of(unit)
  if not STARTS[unit] then error(("datetime: unknown unit %q"):format(tostring(unit)), 2) end
  local next_start = self:start_of(unit):add(NEXT[unit])
  if self.kind == "date" then return next_start:add({ days = -1 }) end
  return next_start:add({ nanoseconds = -1 })
end

--- Returns the day of the week as a name and as its ISO number.
---
--- The name is lowercase English, and the number runs from 1 (Monday) to 7 (Sunday).
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 1, 31):weekday() --> "saturday", 6
--- ```
---@return string name the day of the week, such as `"saturday"`
---@return integer number the ISO number of the day, from 1 to 7
function Value:weekday()
  local n = iso_weekday(fields_of(self).days)
  return WEEKDAYS[n], n
end

--- Returns the day of the year, from 1 to 366.
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 9, 30):day_of_year() --> 273
--- ```
---@return integer day the day of the year
function Value:day_of_year()
  local f = fields_of(self)
  return f.days - days_from_civil(f.year, 1, 1) + 1
end

--- Returns the ISO 8601 week of the value: its year and its number.
---
--- The year may differ from the calendar year near January 1.
---
--- # Examples
---
--- ```lua
--- datetime.date(2010, 1, 3):iso_week() --> 2009, 53
--- ```
---@return integer year the year of the week
---@return integer week the week number, from 1 to 53
function Value:iso_week()
  local f = fields_of(self)
  local thursday = f.days - (iso_weekday(f.days) - 1) + 3 -- the week's Thursday decides its year
  local y = civil_from_days(thursday)
  return y, idiv(thursday - days_from_civil(y, 1, 1), 7) + 1
end

--- Returns the number of days in the month of the value.
---
--- # Examples
---
--- ```lua
--- datetime.date(2028, 2, 1):days_in_month() --> 29
--- ```
---@return integer days the number of days in the month
function Value:days_in_month()
  local f = fields_of(self)
  return days_in_month(f.year, f.month)
end

--- Returns `true` if the year of the value is a leap year.
---
--- # Examples
---
--- ```lua
--- datetime.date(2028, 2, 1):is_leap_year() --> true
--- ```
---@return boolean leap whether the year has a February 29
function Value:is_leap_year()
  return is_leap(fields_of(self).year)
end

--- Returns the date part of the value, as a date.
---
--- # Examples
---
--- ```lua
--- datetime.from_timestamp(1790794985, "UTC"):date():format() --> "2026-09-30"
--- ```
---@return std.datetime.value date the date part
function Value:date()
  return make("date", { days = fields_of(self).days })
end

--- Returns a date at a time of day: local, or in a zone.
---
--- A value that is not a date raises.
---
--- # Examples
---
--- ```lua
--- datetime.date(2026, 3, 8):at(datetime.time(9, 0), "America/New_York"):format() --> "2026-03-08T09:00:00-04:00"
--- ```
---@param t std.datetime.time the time of day
---@param zone? string|std.datetime.zone the zone; the result is local without one
---@return std.datetime.value value the date and time
function Value:at(t, zone)
  if self.kind ~= "date" then error("datetime: at() is for dates", 2) end
  if getmetatable(t) ~= Time then error("bad argument #1 to 'at' (a datetime.time expected)", 2) end
  local secs = self.days * 86400 + t.hour * 3600 + t.minute * 60 + t.second
  return from_local(secs, t.nanosecond, zone_arg(zone, 2, "at"))
end

--- Returns the same instant in another zone.
---
--- A local value takes the zone, and keeps its wall time. A date has no time to convert and raises.
---
--- # Examples
---
--- ```lua
--- local meeting = datetime.datetime({year = 2026, month = 3, day = 8, hour = 9}, "America/New_York")
--- meeting:to_zone("Europe/Madrid"):format() --> "2026-03-08T14:00:00+01:00"
--- ```
---@param zone string|std.datetime.zone the zone to convert to
---@return std.datetime.value value the same instant in `zone`
function Value:to_zone(zone)
  local z = zone_arg(zone, 1, "to_zone")
  if not z then error("bad argument #1 to 'to_zone' (zone expected)", 2) end
  if self.kind == "zoned" then return make("zoned", { utc = self.utc, ns = self.ns, zone = z }) end
  if self.kind == "local" then return from_local(self.secs, self.ns, z) end
  error("datetime: a date has no time to convert", 2)
end

--- Returns the seconds since the epoch of a zoned value, with its fraction.
---
--- A date or a local value has no instant, and raises: give it a zone first.
---
--- # Examples
---
--- ```lua
--- datetime.from_timestamp(1790794985.5, "UTC"):timestamp() --> 1790794985.5
--- ```
---@return number seconds the seconds since the epoch
function Value:timestamp()
  if self.kind ~= "zoned" then error(("datetime: a %s value has no timestamp: give it a zone"):format(self.kind), 2) end
  return self.utc + self.ns / 1e9
end

local MONTH_ABBR, DAY_ABBR = {}, {}
for i, m in ipairs(MONTHS) do MONTH_ABBR[i] = m:sub(1, 1):upper() .. m:sub(2, 3) end
for i, d in ipairs(WEEKDAYS) do DAY_ABBR[i] = d:sub(1, 1):upper() .. d:sub(2, 3) end
local function title(s) return s:sub(1, 1):upper() .. s:sub(2) end

--- Returns the value as text: ISO 8601 by default, or as a layout says.
---
--- The default is `2026-03-08`, `2026-03-08T09:00:00`, `2026-03-08T09:00:00-04:00`, or
--- `...Z` in UTC. A layout takes the strftime directives `%Y %y %m %d %e %H %I %M %S
--- %p %f %j %a %A %b %B %u %w %V %G %z %:z %Z %s %F %T %%`. The names are English.
---
--- # Examples
---
--- ```lua
--- local meeting = datetime.datetime({year = 2026, month = 3, day = 8, hour = 9}, "America/New_York")
--- meeting:format("%Y-%m-%d %H:%M %Z") --> "2026-03-08 09:00 EDT"
--- ```
---@param layout? string the layout; ISO 8601 by default
---@return string text the value as text
function Value:format(layout)
  local f = fields_of(self)
  if layout == nil then
    local date = ("%04d-%02d-%02d"):format(f.year, f.month, f.day)
    if self.kind == "date" then return date end
    local text = ("%sT%02d:%02d:%02d%s"):format(date, f.hour, f.minute, f.second, fraction(f.nanosecond))
    if self.kind == "local" then return text end
    if self.zone == UTC then return text .. "Z" end
    return text .. offset_text(f.offset, true)
  end
  return (layout:gsub("%%(:?)(.)", function(colon, c)
    if colon == ":" and c ~= "z" then return nil end
    if c == "Y" then return ("%04d"):format(f.year) end
    if c == "y" then return ("%02d"):format(f.year % 100) end
    if c == "m" then return ("%02d"):format(f.month) end
    if c == "d" then return ("%02d"):format(f.day) end
    if c == "e" then return ("%2d"):format(f.day) end
    if c == "H" then return ("%02d"):format(f.hour) end
    if c == "I" then return ("%02d"):format((f.hour + 11) % 12 + 1) end
    if c == "M" then return ("%02d"):format(f.minute) end
    if c == "S" then return ("%02d"):format(f.second) end
    if c == "p" then return f.hour < 12 and "AM" or "PM" end
    if c == "f" then return ("%06d"):format(floor(f.nanosecond / 1000)) end
    if c == "j" then return ("%03d"):format(self:day_of_year()) end
    if c == "a" then return DAY_ABBR[iso_weekday(f.days)] end
    if c == "A" then return title(WEEKDAYS[iso_weekday(f.days)]) end
    if c == "b" then return MONTH_ABBR[f.month] end
    if c == "B" then return title(MONTHS[f.month]) end
    if c == "u" then return tostring(iso_weekday(f.days)) end
    if c == "w" then return tostring(iso_weekday(f.days) % 7) end
    if c == "V" then return ("%02d"):format(select(2, self:iso_week())) end
    if c == "G" then return ("%04d"):format((self:iso_week())) end
    if c == "F" then return ("%04d-%02d-%02d"):format(f.year, f.month, f.day) end
    if c == "T" then return ("%02d:%02d:%02d"):format(f.hour, f.minute, f.second) end
    if c == "z" then return self.kind == "zoned" and offset_text(f.offset, colon == ":") or "" end
    if c == "Z" then return self.kind == "zoned" and f.abbr or "" end
    if c == "s" then return ("%d"):format(self:timestamp()) end
    if c == "%" then return "%" end
    return nil
  end))
end

--- Returns the value as text: [`format`] with no layout.
---
--- # Examples
---
--- ```lua
--- tostring(datetime.date(2026, 3, 8)) --> "2026-03-08"
--- ```
Value.__tostring = function(v) return v:format() end

-- --- parsing ------------------------------------------------------------------

local function invalid(text)
  return nil, ("datetime.parse: invalid date or time %q"):format(text), "invalid"
end

local MONTH_BY_NAME = {}
for i, m in ipairs(MONTHS) do
  MONTH_BY_NAME[m] = i
  MONTH_BY_NAME[m:sub(1, 3)] = i
end

-- Parses with a layout: fields, or nil.
local function parse_layout(text, layout)
  local f = {}
  local pos, i = 1, 1
  while i <= #layout do
    local c = layout:sub(i, i)
    if c == "%" then
      local d = layout:sub(i + 1, i + 1)
      local colon = false
      if d == ":" then
        colon, d = true, layout:sub(i + 2, i + 2)
        i = i + 1
      end
      local value
      local function digits(min, max)
        local s = text:match("^" .. ("%d"):rep(min) .. ("%d?"):rep(max - min), pos)
        if not s then return nil end
        pos = pos + #s
        return tonumber(s)
      end
      if d == "Y" then
        value = digits(4, 4); f.year = value
      elseif d == "y" then
        value = digits(2, 2); f.year = value and (value < 69 and 2000 + value or 1900 + value)
      elseif d == "m" then
        value = digits(1, 2); f.month = value
      elseif d == "d" or d == "e" then
        if d == "e" and text:sub(pos, pos) == " " then pos = pos + 1 end
        value = digits(1, 2); f.day = value
      elseif d == "H" then
        value = digits(1, 2); f.hour = value
      elseif d == "I" then
        value = digits(1, 2); f.hour12 = value
      elseif d == "M" then
        value = digits(1, 2); f.minute = value
      elseif d == "S" then
        value = digits(1, 2); f.second = value
      elseif d == "f" then
        local s = text:match("^%d+", pos)
        if s then
          pos = pos + #s
          value = floor(tonumber((s .. "000000000"):sub(1, 9)) or 0)
        end
        f.nanosecond = value
      elseif d == "p" then
        local s = text:sub(pos, pos + 1):upper()
        if s == "AM" or s == "PM" then value, f.pm, pos = s, s == "PM", pos + 2 end
      elseif d == "b" or d == "B" then
        local word = text:match("^%a+", pos)
        value = word and MONTH_BY_NAME[word:lower()]
        if value then pos, f.month = pos + #word, value end
      elseif d == "z" then
        if text:sub(pos, pos) == "Z" then
          value, pos = 0, pos + 1
        else
          local s = text:match(colon and "^[%+%-]%d%d:%d%d" or "^[%+%-]%d%d:?%d%d", pos)
          value = s and parse_offset(s)
          if s then pos = pos + #s end
        end
        f.offset = value
      elseif d == "%" then
        value = text:sub(pos, pos) == "%" and "%" or nil
        pos = pos + 1
      else
        error(("datetime.parse: unsupported directive %%%s"):format(d), 4)
      end
      if value == nil then return nil end
      i = i + 2
    else
      if text:sub(pos, pos) ~= c then return nil end
      pos, i = pos + 1, i + 1
    end
  end
  if pos <= #text then return nil end
  if f.hour12 then
    if f.hour12 < 1 or f.hour12 > 12 then return nil end
    f.hour = f.hour12 % 12 + (f.pm and 12 or 0)
  end
  return f
end

-- Builds a value from parsed fields; nil when they are out of range.
local function build(f, opts)
  if not (f.year and f.month and f.day) then
    if f.hour and not f.year then
      local ok, t = pcall(datetime.time, f.hour, f.minute or 0, f.second or 0, f.nanosecond or 0)
      return ok and t or nil
    end
    return nil
  end
  if f.month < 1 or f.month > 12 or f.year < 1 or f.year > 9999 then return nil end
  if f.day < 1 or f.day > days_in_month(f.year, f.month) then return nil end
  if not f.hour then
    if opts.zone == nil and f.offset == nil then return datetime.date(f.year, f.month, f.day) end
    f.hour = 0
  end
  if f.hour > 23 or (f.minute or 0) > 59 or (f.second or 0) > 59 then return nil end
  local zone = opts.zone
  if f.offset then zone = f.offset == 0 and UTC or fixed_zone(f.offset, offset_text(f.offset, true)) end
  local ok, value = pcall(datetime.datetime, {
    year = f.year,
    month = f.month,
    day = f.day,
    hour = f.hour,
    minute = f.minute,
    second = f.second,
    nanosecond = f.nanosecond,
    fold = opts.fold,
  }, zone)
  if not ok then return nil end
  if f.offset and opts.zone then value = value:to_zone(opts.zone) end
  return value
end

--- The options of [`parse`].
---@class std.datetime.parse_options
---@field zone? string|std.datetime.zone the zone of a text without an offset, and the zone it converts to; the local zone when nil
---@field layout? string the directives to read the text with; ISO 8601 or RFC 3339 when nil
---@field fold? integer `2` picks the second occurrence of a repeated time; `1` by default

--- Returns the date or the time that `text` names.
---
--- Without `layout`, the text is ISO 8601 or RFC 3339: `2026-03-08`,
--- `2026-03-08T09:00`, `2026-03-08 09:00:00.5`, `...Z` or `...-05:00`, or a time
--- alone such as `09:00:00`. With `layout`, it takes the directives of
--- `value:format`. Without an offset in the text, the value is
--- local, or in `opts.zone`. With one, the value keeps that offset, and is converted
--- to `opts.zone` when it is given.
---
--- # Examples
---
--- ```lua
--- datetime.parse("2026-03-08 09:00", {zone = "America/New_York"}):format() --> "2026-03-08T09:00:00-04:00"
--- datetime.parse("08/03/2026", {layout = "%d/%m/%Y"}):format() --> "2026-03-08"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the text is not a date or a time in the form, or it names a day or a time that does not exist.
---
--- ```lua
--- local value, message, code = datetime.parse("2026-02-30")
--- code --> "invalid"
--- ```
---@param text string the text to parse
---@param opts? std.datetime.parse_options
---@return (std.datetime.value|std.datetime.time)? value the date, the date and time, or the time of day
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function datetime.parse(text, opts)
  if type(text) ~= "string" then error("bad argument #1 to 'parse' (string expected)", 2) end
  if opts ~= nil and type(opts) ~= "table" then error("bad argument #2 to 'parse' (table expected)", 2) end
  opts = opts or {}
  opts = { zone = zone_arg(opts.zone, 2, "datetime.parse"), layout = opts.layout, fold = opts.fold }
  local f
  if opts.layout then
    f = parse_layout(text, opts.layout)
  else
    local y, m, d, rest = text:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)(.*)$")
    if y then
      f = { year = tonumber(y), month = tonumber(m), day = tonumber(d) }
      if rest ~= "" then
        local h, mi, after = rest:match("^[Tt ](%d%d):(%d%d)(.*)$")
        if not h then return invalid(text) end
        f.hour, f.minute = tonumber(h), tonumber(mi)
        local s, frac, zone = after:match("^:(%d%d)(%.?%d*)(.*)$")
        if s then
          f.second = tonumber(s)
          if frac ~= "" then
            if #frac < 2 then return invalid(text) end
            f.nanosecond = floor(tonumber((frac:sub(2) .. "000000000"):sub(1, 9)) or 0)
          end
        else
          zone = after
        end
        if zone ~= "" then
          if zone == "Z" or zone == "z" then
            f.offset = 0
          else
            f.offset = parse_offset(zone)
            if not f.offset then return invalid(text) end
          end
        end
      end
    else
      local h, mi, s, frac = text:match("^(%d%d):(%d%d):?(%d?%d?)(%.?%d*)$")
      if not h then return invalid(text) end
      f = { hour = tonumber(h), minute = tonumber(mi), second = tonumber(s) or 0 }
      if frac ~= "" then f.nanosecond = floor(tonumber((frac:sub(2) .. "000000000"):sub(1, 9)) or 0) end
    end
  end
  local value = f and build(f, opts)
  if not value then return invalid(text) end
  return value
end

--- Returns `true` if `x` is a value of this module. A value is a date, a local date-time or a date-time in a zone.
---
--- # Examples
---
--- ```lua
--- datetime.is(datetime.date(2026, 1, 31)) --> true
--- datetime.is(1) --> false
--- ```
---@param x any the value to check
---@return boolean is whether `x` is a value of this module
function datetime.is(x)
  return getmetatable(x) == Value
end

return datetime
