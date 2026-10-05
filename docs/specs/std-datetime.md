# Spec: `@std.datetime`

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
(id `std-datetime`, decision 7).

## Objective

Calendar dates and times done right: dates without times, local times
in a named zone, arithmetic that understands months and daylight saving
time, ISO weeks, parsing and formatting — the same results on every
machine.

## API

```lua
local datetime = require("@std.datetime")

local d = datetime.date(2026, 1, 31)
print(d:add({months = 1}))                         --> 2026-02-28 (clamped)
print(d:weekday(), d:iso_week())                    --> "saturday" 2026, 5
local meeting = datetime.parse("2026-03-08 09:00", {zone = "America/New_York"})
print(meeting:to_zone("Europe/Madrid"):format("%Y-%m-%d %H:%M %Z"))
print(datetime.now("America/Panama"))
print(datetime.diff(a, b, "days"))
```

| Value | |
|---|---|
| `datetime.date(y, m, d)` | A calendar date |
| `datetime.time(h, mi, s?, ns?)` | A time of day |
| `datetime.datetime(fields, zone?)` | A date and time in a zone (`"UTC"`, `"local"`, an IANA name or an offset `"+05:30"`); without a zone, a local (floating) date-time |
| `datetime.now(zone?)`, `datetime.today(zone?)` | |
| `datetime.from_timestamp(t, zone?)`, `dt:timestamp()` | Bridges to `@std.time` (seconds since the epoch) |
| `datetime.parse(text, opts?)` | ISO 8601 / RFC 3339 forms, or a `layout` (strftime-like); `nil, message, "invalid"` |
| `datetime.zone(name)`, `datetime.zones()` | A zone (offsets and transitions), the names available |

Methods: `add({years, months, weeks, days, hours, minutes, seconds})`,
`sub`, `diff(other, unit)`, `start_of(unit)`, `end_of(unit)`,
`weekday()`, `day_of_year()`, `iso_week()`, `days_in_month()`,
`is_leap_year()`, `to_zone(z)`, `format(layout?)` (default ISO 8601),
comparisons (`==`, `<`), `tostring`.

## Behavior

- Month arithmetic clamps to the month's last day (Jan 31 + 1 month =
  Feb 28/29); `add({days = 1})` across a DST change keeps the wall time,
  `add({hours = 24})` keeps the elapsed time.
- A local time that does not exist (in a DST gap) moves forward by the
  gap; an ambiguous one (in an overlap) takes the earlier offset unless
  `{fold = 2}`.
- Proleptic Gregorian calendar, years 1–9999, nanosecond resolution.

## Technical design

Mixed module. Calendar math in Lua (days from civil, Howard Hinnant's
algorithms). Zones from **IANA's tzdata**, pinned in
`scripts/deps.lock`: at build time `zic` (compiled by luna's own
compiler from the tzcode release, never the host's) turns the sources
into TZif data, which the core embeds (slim format) and reads. The same
tzdata on every machine: the system's `/usr/share/zoneinfo` is not used,
except to find the name of the local zone (`TZ`, `/etc/localtime`).

## Testing strategy

`tests/std/datetime_test.lua`: calendar algorithms over the whole range
against `time.date`; month-end clamping; DST gaps and overlaps in
several zones; ISO weeks at year boundaries (the standard's examples);
parse/format round trips; conversions between zones for known
instants. Runs as a binary on the three targets.

## Success criteria

1. Conversions agree with IANA's own test data for the zones tested.
2. A binary gives the same answers on any machine, with or without
   `/usr/share/zoneinfo`.

## Decisions

1. Embedded tzdata, not the system's: reproducible results (map review
   left it to this spec). Its size is reported in the decisions once
   measured; if too large, only binaries that use named zones carry it.
