---
title: Dates and time
order: 50
---

# Dates and time

These modules read and write dates and times, convert them between zones, and measure durations.

| Module | What it is for |
|---|---|
| [`@std.datetime`] | Dates, times and time zones from the IANA database that luna includes. |
| [`@std.time`] | The current time, the monotonic clock, durations and sleep. |

Use [`@std.datetime`] for calendar work, such as adding days or converting a time to another zone. Use [`@std.time`] for the clock of a program, such as the time that a task takes.

## See also

- [Work with dates and time zones](../guides/dates.md): dates in practice.
