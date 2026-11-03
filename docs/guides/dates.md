---
title: Work with dates and time zones
order: 210
---

# Work with dates and time zones

[`@std.datetime`] parses, formats and converts dates and times, with the time zones of the IANA database that luna includes. [`@std.time`] gives the current time and the durations of a program. A date-time that has a zone keeps its zone, so a conversion to another zone gives the same moment in that zone.

## Parse a date and time

[`datetime.parse`] reads ISO 8601 and RFC 3339 text. Text without an offset is a local date-time. Pass `zone` to say which zone it is in:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:format() --> "2026-03-08T09:00:00-04:00"
```

The offset `-04:00` is the daylight saving offset of New York on that date. Luna chooses it from the zone, not from the text.

## Convert to another zone

`value:to_zone` returns the same moment in another zone. The result of `value:format` shows the offset of that zone:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:to_zone("Europe/Madrid"):format() --> "2026-03-08T14:00:00+01:00"
```

## Format with a layout

`value:format` takes a layout, which is a string of `strftime` directives such as `%Y`, `%m` and `%d`:

```lua
local datetime = require("@std.datetime")

local day = datetime.date(2026, 3, 8)
day:format("%d/%m/%Y") --> "08/03/2026"
```

To read a date in a layout, pass the layout to [`datetime.parse`] as `layout`:

```lua
local datetime = require("@std.datetime")

local day = assert(datetime.parse("08/03/2026", { layout = "%d/%m/%Y" }))
day:format() --> "2026-03-08"
```

## Add and compare

`value:add` moves a date by years, months, weeks, days, hours, minutes or seconds. `value:diff` gives the difference between two values:

```lua
local datetime = require("@std.datetime")

local start = datetime.date(2026, 3, 8)
start:add({ days = 30 }):format() --> "2026-04-07"
datetime.date(2026, 1, 31):add({ months = 1 }):format() --> "2026-02-28"
```

When the day does not exist in the target month, the result is the last day of that month. Adding a month to 31 January 2026 gives 28 February 2026.

## Read a Unix timestamp

[`datetime.from_timestamp`] turns the seconds since 1970 into a value in a zone, and `value:timestamp` turns a value back into seconds:

```lua
local datetime = require("@std.datetime")

local t = datetime.from_timestamp(0)
t:format() --> "1970-01-01T00:00:00Z"
t:timestamp() --> 0
```

## Write durations

[`time.format_duration`] writes a number of seconds as text, and [`time.parse_duration`] reads that text back:

```lua
local time = require("@std.time")

time.format_duration(90) --> "1m30s"
time.parse_duration("1h30m") --> 5400
```

## Get the current time

[`time.now`] returns the current time in seconds since 1970, with a fraction. [`datetime.now`] returns the current date-time in a zone. Both change on every call, so tests check them against a range, not a value:

```lua no-run
local datetime = require("@std.datetime")
local time = require("@std.time")

local started = time.now()
print(datetime.now("Europe/Madrid"):format())
print(time.now() - started)
```

## What can go wrong

- `nil`, a message and the code `invalid`: the text is not a date or time in the forms that [`datetime.parse`] accepts. Use `layout` for other forms.
- An unknown zone name gives an error. Check the spelling against [`datetime.zones`].
- A local time that does not exist, such as 02:30 on 2026-03-08 in New York, moves forward to 03:30, with the offset `-04:00`. Give a zone and check the result when the clocks change.

## See also

- [Read configuration files](settings.md): dates in TOML and YAML files.
- [`@std.time`]: the clock and the durations of a program.
