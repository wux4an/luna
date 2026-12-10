/*
 *  ________________________________________
 * / luna/src/std/time/calendar_windows.c   \
 * |                                        |
 * | @std.time calendar on Windows: its own |
 * | rules                                  |
 * |                                        |
 * | License: MPL 2.0                       |
 * |                                        |
 * \ Copyright (c) 2026 wux4an              /
 *  ----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include <errno.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <windows.h>

#include "calendar.h"

/* Windows' C library converts only 1970 to the year 3000, and reads the zone from the system's names ("Eastern Standard
 * Time (Mexico)") whatever TZ says. Here the calendar is computed (any 64-bit time, as glibc and musl do), and the
 * local zone is TZ read as POSIX does (`EST5EDT`, `<-03>3`, `CET-1CEST,M3.5.0,M10.5.0/3`), or, without TZ, the system's
 * own rules. */

static int64_t luna_floor_div(int64_t a, int64_t b) {
    int64_t q = a / b;
    return (a % b != 0 && ((a < 0) != (b < 0))) ? q - 1 : q;
}

/* Days since 1970-01-01 of a civil date (Howard Hinnant's algorithm). */
static int64_t luna_days_from_civil(int64_t y, int64_t m, int64_t d) {
    y -= m <= 2;
    int64_t era = luna_floor_div(y, 400);
    int64_t yoe = y - era * 400;
    int64_t doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
    int64_t doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return era * 146097 + doe - 719468;
}

static void luna_civil_from_days(int64_t z, int64_t *year, int *month, int *day) {
    z += 719468;
    int64_t era = luna_floor_div(z, 146097);
    int64_t doe = z - era * 146097;
    int64_t yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    int64_t y = yoe + era * 400;
    int64_t doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    int64_t mp = (5 * doy + 2) / 153;
    *day = (int)(doy - (153 * mp + 2) / 5 + 1);
    *month = (int)(mp < 10 ? mp + 3 : mp - 9);
    *year = y + (*month <= 2);
}

static int luna_is_leap(int64_t y) {
    return (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
}

static struct tm *luna_gmtime_r(const time_t *secs, struct tm *tm) {
    int64_t t = (int64_t)*secs;
    int64_t days = luna_floor_div(t, 86400);
    int64_t rest = t - days * 86400;
    int64_t year;
    int month, day;
    luna_civil_from_days(days, &year, &month, &day);
    if (year - 1900 > INT32_MAX || year - 1900 < INT32_MIN) {
        errno = EOVERFLOW;
        return NULL;
    }
    memset(tm, 0, sizeof *tm);
    tm->tm_year = (int)(year - 1900);
    tm->tm_mon = month - 1;
    tm->tm_mday = day;
    tm->tm_hour = (int)(rest / 3600);
    tm->tm_min = (int)(rest % 3600 / 60);
    tm->tm_sec = (int)(rest % 60);
    tm->tm_wday = (int)(((days % 7) + 11) % 7); /* (1970-01-01 was a Thursday) */
    tm->tm_yday = (int)(days - luna_days_from_civil(year, 1, 1));
    return tm;
}

/* Seconds since the epoch of broken-down UTC fields, which may be out of range (they normalize). */
static time_t luna_timegm(struct tm *tm) {
    int64_t month = tm->tm_mon;
    int64_t year = (int64_t)tm->tm_year + 1900 + luna_floor_div(month, 12);
    month -= luna_floor_div(month, 12) * 12;
    int64_t days = luna_days_from_civil(year, month + 1, 1) + ((int64_t)tm->tm_mday - 1);
    return (time_t)(days * 86400 + (int64_t)tm->tm_hour * 3600 + (int64_t)tm->tm_min * 60 + tm->tm_sec);
}

/* A zone: offsets east of UTC in seconds, and the rules of daylight saving time. */
typedef struct {
    int kind; /* 'M' month.week.day, 'J' day of the year 1..365 without Feb 29, 'N' day 0..365 */
    int month, week, wday;
    int64_t day;
    int64_t time; /* seconds after midnight, local */
} luna_rule;

typedef struct {
    long std_off, dst_off;
    int has_dst;
    luna_rule start, end;
    char std_name[64], dst_name[64];
} luna_zone;

static const char *luna_tz_name(const char *at, char *name) {
    size_t n = 0;
    if (*at == '<') {
        for (++at; *at && *at != '>'; ++at)
            if (n < 63)
                name[n++] = *at;
        if (*at != '>' || n == 0)
            return NULL;
        ++at;
    } else {
        for (; (*at >= 'a' && *at <= 'z') || (*at >= 'A' && *at <= 'Z'); ++at)
            if (n < 63)
                name[n++] = *at;
        if (n < 3)
            return NULL;
    }
    name[n] = '\0';
    return at;
}

/* [+-]hh[:mm[:ss]] in seconds; NULL when absent. */
static const char *luna_tz_time(const char *at, int64_t *seconds) {
    int sign = 1;
    if (*at == '+' || *at == '-') {
        sign = *at == '-' ? -1 : 1;
        ++at;
    }
    if (*at < '0' || *at > '9')
        return NULL;
    int64_t total = 0, part = 0;
    for (int field = 0; field < 3; ++field) {
        part = 0;
        for (; *at >= '0' && *at <= '9'; ++at)
            part = part * 10 + (*at - '0');
        total += part * (field == 0 ? 3600 : field == 1 ? 60 : 1);
        if (*at != ':')
            break;
        ++at;
    }
    *seconds = sign * total;
    return at;
}

static const char *luna_tz_rule(const char *at, luna_rule *rule) {
    rule->time = 7200;
    if (*at == 'M') {
        rule->kind = 'M';
        char *end;
        rule->month = (int)strtol(at + 1, &end, 10);
        if (*end != '.')
            return NULL;
        rule->week = (int)strtol(end + 1, &end, 10);
        if (*end != '.')
            return NULL;
        rule->wday = (int)strtol(end + 1, &end, 10);
        at = end;
        if (rule->month < 1 || rule->month > 12 || rule->week < 1 || rule->week > 5 || rule->wday < 0 || rule->wday > 6)
            return NULL;
    } else {
        rule->kind = *at == 'J' ? 'J' : 'N';
        if (*at == 'J')
            ++at;
        if (*at < '0' || *at > '9')
            return NULL;
        char *end;
        rule->day = strtol(at, &end, 10);
        at = end;
    }
    if (*at == '/') {
        at = luna_tz_time(at + 1, &rule->time);
        if (!at)
            return NULL;
    }
    return at;
}

/* TZ as POSIX writes it; 0 when it is not (a ":file" name, or nothing). */
static int luna_parse_tz(const char *tz, luna_zone *zone) {
    memset(zone, 0, sizeof *zone);
    if (!tz || !*tz || *tz == ':')
        return 0;
    const char *at = luna_tz_name(tz, zone->std_name);
    int64_t seconds;
    if (!at || !(at = luna_tz_time(at, &seconds)))
        return 0;
    zone->std_off = (long)-seconds;
    if (!*at)
        return 1;
    at = luna_tz_name(at, zone->dst_name);
    if (!at)
        return 0;
    zone->has_dst = 1;
    zone->dst_off = zone->std_off + 3600;
    if (*at && *at != ',') {
        const char *after = luna_tz_time(at, &seconds);
        if (!after)
            return 0;
        zone->dst_off = (long)-seconds;
        at = after;
    }
    if (*at == ',') {
        at = luna_tz_rule(at + 1, &zone->start);
        if (!at || *at != ',')
            return 0;
        at = luna_tz_rule(at + 1, &zone->end);
        if (!at || *at)
            return 0;
    } else if (*at) {
        return 0;
    } else {
        /* (no rules: the United States', as musl and glibc's posixrules have them) */
        luna_tz_rule("M3.2.0", &zone->start);
        luna_tz_rule("M11.1.0", &zone->end);
    }
    return 1;
}

static void luna_system_rule(const SYSTEMTIME *at, luna_rule *rule) {
    rule->kind = 'M';
    rule->month = at->wMonth;
    rule->week = at->wDay;
    rule->wday = at->wDayOfWeek;
    rule->time = at->wHour * 3600 + at->wMinute * 60 + at->wSecond;
}

/* The zone of this call: TZ, else the system's own. */
static void luna_current_zone(luna_zone *zone) {
    if (luna_parse_tz(getenv("TZ"), zone))
        return;
    memset(zone, 0, sizeof *zone);
    DYNAMIC_TIME_ZONE_INFORMATION info;
    DWORD kind = GetDynamicTimeZoneInformation(&info);
    if (kind == TIME_ZONE_ID_INVALID) {
        strcpy(zone->std_name, "UTC");
        return;
    }
    zone->std_off = -(long)(info.Bias + info.StandardBias) * 60;
    WideCharToMultiByte(CP_UTF8, 0, info.StandardName, -1, zone->std_name, sizeof zone->std_name, NULL, NULL);
    if (info.StandardDate.wMonth != 0 && info.DaylightDate.wMonth != 0) {
        zone->has_dst = 1;
        zone->dst_off = -(long)(info.Bias + info.DaylightBias) * 60;
        WideCharToMultiByte(CP_UTF8, 0, info.DaylightName, -1, zone->dst_name, sizeof zone->dst_name, NULL, NULL);
        luna_system_rule(&info.DaylightDate, &zone->start);
        luna_system_rule(&info.StandardDate, &zone->end);
    }
}

/* The local time at which a rule fires in `year`, as seconds from the epoch of that wall clock. */
static int64_t luna_rule_local(const luna_rule *rule, int64_t year) {
    int64_t days;
    if (rule->kind == 'M') {
        int64_t first = luna_days_from_civil(year, rule->month, 1);
        int first_wday = (int)(((first % 7) + 11) % 7);
        int day = 1 + (rule->wday - first_wday + 7) % 7 + (rule->week - 1) * 7;
        static const int length[] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
        int month_days = length[rule->month - 1] + (rule->month == 2 && luna_is_leap(year));
        while (day > month_days)
            day -= 7;
        days = first + day - 1;
    } else if (rule->kind == 'J') {
        days = luna_days_from_civil(year, 1, 1) + rule->day - 1 + (luna_is_leap(year) && rule->day >= 60);
    } else {
        days = luna_days_from_civil(year, 1, 1) + rule->day;
    }
    return days * 86400 + rule->time;
}

/* Is the instant `t` (UTC seconds) in daylight saving time under `zone`? */
static int luna_in_dst(const luna_zone *zone, int64_t t) {
    if (!zone->has_dst)
        return 0;
    struct tm tm;
    time_t shifted = (time_t)(t + zone->std_off);
    if (!luna_gmtime_r(&shifted, &tm))
        return 0;
    int64_t year = (int64_t)tm.tm_year + 1900;
    int64_t start = luna_rule_local(&zone->start, year) - zone->std_off;
    int64_t end = luna_rule_local(&zone->end, year) - zone->dst_off;
    return start <= end ? (t >= start && t < end) : (t >= start || t < end);
}

static struct tm *luna_localtime_r(const time_t *secs, struct tm *tm) {
    luna_zone zone;
    luna_current_zone(&zone);
    int dst = luna_in_dst(&zone, (int64_t)*secs);
    time_t shifted = (time_t)((int64_t)*secs + (dst ? zone.dst_off : zone.std_off));
    if (!luna_gmtime_r(&shifted, tm))
        return NULL;
    tm->tm_isdst = dst;
    return tm;
}

/* mktime: the instant of local fields (isdst unknown): the earlier one when a wall clock reading happens twice, and the
 * one a gap's reading is moved to (02:30 that was skipped is 03:30). */
static time_t luna_mktime(struct tm *tm) {
    luna_zone zone;
    luna_current_zone(&zone);
    struct tm copy = *tm;
    int64_t local = (int64_t)luna_timegm(&copy);
    int64_t as_std = local - zone.std_off;
    if (!zone.has_dst)
        return (time_t)as_std;
    int64_t as_dst = local - zone.dst_off;
    int dst_fits = luna_in_dst(&zone, as_dst);
    int std_fits = !luna_in_dst(&zone, as_std);
    if (dst_fits)
        return (time_t)as_dst;
    (void)std_fits;
    return (time_t)as_std;
}

/* The offset east of UTC and the name of the zone of a local broken-down time. */
static long luna_gmtoff(const struct tm *local) {
    luna_zone zone;
    luna_current_zone(&zone);
    return local->tm_isdst > 0 ? zone.dst_off : zone.std_off;
}
static const char *luna_zone_name(const struct tm *local) {
    static __thread luna_zone zone;
    luna_current_zone(&zone);
    return local->tm_isdst > 0 && zone.dst_name[0] ? zone.dst_name : zone.std_name;
}

struct tm *luna_time_gmtime(const time_t *secs, struct tm *tm) {
    return luna_gmtime_r(secs, tm);
}

struct tm *luna_time_localtime(const time_t *secs, struct tm *tm) {
    return luna_localtime_r(secs, tm);
}

time_t luna_time_timegm(struct tm *tm) {
    return luna_timegm(tm);
}

time_t luna_time_mktime(struct tm *tm) {
    return luna_mktime(tm);
}

long luna_time_gmtoff(const struct tm *local) {
    return luna_gmtoff(local);
}

const char *luna_time_zone(const struct tm *local) {
    return luna_zone_name(local);
}
