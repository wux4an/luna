/*
 *  _______________________________________
 * / luna/src/std/time/calendar_posix.c    \
 * |                                       |
 * | @std.time calendar on Linux and macOS |
 * |                                       |
 * | License: MPL 2.0                      |
 * |                                       |
 * \ Copyright (c) 2026 wux4an             /
 *  ---------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#define _GNU_SOURCE /* timegm, tm_gmtoff, tm_zone */

#include "calendar.h"

#include <time.h>

struct tm *luna_time_gmtime(const time_t *secs, struct tm *tm) {
    return gmtime_r(secs, tm);
}

struct tm *luna_time_localtime(const time_t *secs, struct tm *tm) {
    return localtime_r(secs, tm);
}

time_t luna_time_timegm(struct tm *tm) {
    return timegm(tm);
}

time_t luna_time_mktime(struct tm *tm) {
    return mktime(tm);
}

long luna_time_gmtoff(const struct tm *local) {
    return local->tm_gmtoff;
}

const char *luna_time_zone(const struct tm *local) {
    return local->tm_zone;
}
