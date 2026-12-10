/*
 *  ___________________________________
 * / luna/src/std/time/calendar.h      \
 * |                                   |
 * | @std.time: the calendar interface |
 * |                                   |
 * | License: MPL 2.0                  |
 * |                                   |
 * \ Copyright (c) 2026 wux4an         /
 *  -----------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_TIME_CALENDAR_H
#define LUNA_STD_TIME_CALENDAR_H

#include <time.h>

/* The calendar of a broken-down time, one implementation per kind of system (calendar_posix.c: the C library's;
 * calendar_windows.c: its own, as Windows' C library reaches only 1970 to the year 3000 and reads the zone from the
 * system's names; internals/specs/native-per-os.md). They behave as gmtime_r, localtime_r, timegm and mktime. */
struct tm *luna_time_gmtime(const time_t *secs, struct tm *tm);
struct tm *luna_time_localtime(const time_t *secs, struct tm *tm);
time_t luna_time_timegm(struct tm *tm);
time_t luna_time_mktime(struct tm *tm);
/* The offset east of UTC and the name of the zone of a local broken-down time. */
long luna_time_gmtoff(const struct tm *local);
const char *luna_time_zone(const struct tm *local);

#endif
