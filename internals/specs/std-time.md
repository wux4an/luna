# Spec: `@std.time`

Status: **implemented**. Plan and tasks: `tasks/archive/std-system/`. Map: [`std-system.md`](std-system.md) (id `std-time`).

## Objective

What Lua 5.1's `os.time`/`os.date` lack: sub-second time, a monotonic
clock, sleeping, durations, and RFC 3339 / strftime formatting and parsing
with UTC offsets, giving the same text on every target.

## API

```lua
local time = require("@std.time")

local started = time.monotonic()
time.sleep(250 * time.millisecond)
print(time.format_duration(time.monotonic() - started))  --> 250.1ms

local now = time.now()                                 --> 1790000000.123456
print(time.format(now))                                --> 2026-09-30T14:03:05-05:00
print(time.format(now, "%Y-%m-%d %H:%M", {utc = true})) --> 2026-09-30 19:03
local t = assert(time.parse("2026-09-30T14:03:05.5Z"))
print(time.date(t).wday)                               --> 4 (Wednesday)
```

### Values

- A **time** is a number of seconds since the Unix epoch (UTC), with a
  fractional part: what `os.time()` returns, plus sub-second precision
  (microseconds for current dates).
- A **duration** is a number of seconds. Constants:
  `time.nanosecond`, `microsecond`, `millisecond`, `second` (1), `minute`,
  `hour`, `day` (86400; no calendar logic).

### Clocks

| Function | Result |
|---|---|
| `time.now()` | The current time |
| `time.monotonic()` | Seconds from an arbitrary point; never goes backwards (for measuring) |
| `time.sleep(seconds)` | `true` after at least that long (interrupted sleeps resume). Negative raises; 0 returns at once. |

### Calendar

| Function | Result |
|---|---|
| `time.date(t, opts?)` | A table with `os.date("*t")`'s fields (`year`, `month`, `day`, `hour`, `min`, `sec`, `wday` (1 = Sunday), `yday`, `isdst`) plus `usec` and `offset` (seconds east of UTC) |
| `time.from_date(fields, opts?)` | The time for a table like `date`'s (`year`, `month`, `day` required; the rest default to 0; out-of-range values normalize, like `mktime`); `invalid` for a non-integer or unrepresentable field |

`opts`: `utc = true` for UTC, or `offset = <seconds>` / `"+05:30"` for a
fixed offset; the default is the local zone.

### Text

| Function | Result |
|---|---|
| `time.format(t, layout?, opts?)` | `t` as text. Default layout: RFC 3339 with the offset (`Z` in UTC) and the fraction only when not zero (up to 6 digits, trailing zeros removed). |
| `time.parse(text, layout?, opts?)` | A time, or `nil, message, "invalid"` naming the position that failed |
| `time.format_duration(d)` | Go's style: `"1h2m3.5s"`, `"250ms"`, `"1.5µs"`, `"0s"`, negative with `-` |
| `time.parse_duration(text)` | Seconds, from Go's units (`ns`, `us`/`µs`, `ms`, `s`, `m`, `h`) combined and fractional (`"1h30m"`, `"1.5s"`, `"-2m"`); `invalid` otherwise |

`layout` uses strftime directives, implemented by Luna (not the C
library) so output is identical on every target and independent of the
locale (English names): `%Y %m %d %H %M %S %y %e %j %a %A %b %B %p %I %u
%w %Z %z %:z %s %F %T %%` plus `%f` (microseconds, 6 digits) and
`%3f`/`%6f`. `parse` accepts the same directives except `%u`/`%w`, with
`%z`/`%:z` accepting `Z`, `%Z` only `UTC`/`GMT`/`Z`, `%f` 1 to 9 digits and
month and weekday names case-insensitive; an unknown directive raises.

Without a layout, `parse` accepts RFC 3339 and its common relatives: a
`T` or a space between date and time, with or without seconds' fraction,
`Z`, `±hh:mm` or `±hhmm`; a date alone (`2026-09-30`) is midnight; a time
without a date is `invalid`. Text without an
offset is local time unless `opts.utc`/`opts.offset` say otherwise. These
are exactly the forms `@std.toml` produces.

## Behavior

- Local time follows the system's zone (`TZ`, else `/etc/localtime`, as
  musl reads them). Named zones other than the local one
  (`America/Panama`) are out of this round; fixed offsets cover
  explicit ones.
- Leap seconds are not represented (like POSIX and Go).
- Times before 1970 are negative numbers and work.

## Technical design

Mixed module (see decision 4): `clock_gettime` (`CLOCK_REALTIME`,
`CLOCK_MONOTONIC`), `nanosleep`, `localtime_r`/`gmtime_r`/`timegm`/`mktime`;
the formatter and the parsers are in C for speed and exactness.

## Testing strategy

`tests/std/time_test.lua`: `now` against `os.time`; `monotonic` never
decreases; `sleep` lasts at least what was asked; `date`/`from_date` round
trips in UTC, local (`TZ` set for the child to a fixed zone, e.g.
`TZ=UTC+5`) and fixed offsets, normalization (`month = 13`), negative
times; `format` of every directive; `parse` of every accepted RFC 3339
form and of layouts, with error positions; duration round trips and Go's
examples. The same file runs in a built binary on the three targets.

## Success criteria

1. Same text for the same time and layout on every target and locale.
2. `format` and `parse` round-trip every RFC 3339 form.
3. Everything available in `luna run` and binaries.

## Decisions

1. Times and durations are plain numbers (seconds), like `os.time`: they
   compare, add and print without a type to learn.
2. strftime directives, implemented by Luna, instead of Go's reference
   layouts: familiar and portable.
3. `date` uses `os.date("*t")`'s field names.

### Taken during implementation

4. **Mixed module**: clocks, `sleep` and the calendar conversions
   (`breakdown`: `gmtime_r`/`localtime_r`; `compose`: `timegm`/`mktime`)
   in C; the API, durations, the formatter and both parsers in Lua, where
   every directive is plain, portable logic. `format_duration` works on whole
   nanoseconds (Go's algorithm), exact for durations below 2^53 ns
   (about 104 days) and to the double's precision beyond.
5. Parse errors are `time.parse: "<text>": position N: <reason>`, N
   counting bytes from 1 (`position 6: month out of range`).
6. `%Z` of a fixed offset is the offset itself (`+05:30`); of the local
   zone, its abbreviation (`EST`); of UTC, `UTC`.
7. `%y` parses as 1969-2068 (00-68 are 20xx), as POSIX `strptime`.
