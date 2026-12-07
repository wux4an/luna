/*
 *  _________________________________
 * / luna/src/std/time/native.c      \
 * |                                 |
 * | @std.time: native core (clocks, |
 * | calendar)                       |
 * |                                 |
 * | License: MPL 2.0                |
 * |                                 |
 * \ Copyright (c) 2026 wux4an       /
 *  ---------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#define _GNU_SOURCE /* timegm, tm_gmtoff, tm_zone */

#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <math.h>
#include <string.h>
#include <time.h>

#ifdef _WIN32
/* Windows' C library has the same conversions under other names, and no tm_gmtoff or tm_zone. */
static struct tm *luna_localtime_r(const time_t *secs, struct tm *tm) {
    return localtime_s(tm, secs) == 0 ? tm : NULL;
}
static struct tm *luna_gmtime_r(const time_t *secs, struct tm *tm) {
    return gmtime_s(tm, secs) == 0 ? tm : NULL;
}
#define localtime_r luna_localtime_r
#define gmtime_r luna_gmtime_r
#define timegm _mkgmtime
/* The offset east of UTC and the zone's name of a local broken-down time. */
static long luna_gmtoff(const struct tm *local) {
    struct tm copy = *local;
    time_t as_utc = _mkgmtime(&copy);
    copy = *local;
    copy.tm_isdst = local->tm_isdst;
    time_t as_local = mktime(&copy);
    return (long)(as_utc - as_local);
}
#define LUNA_GMTOFF(tm) luna_gmtoff(&(tm))
#define LUNA_ZONE(tm) (_tzname[(tm).tm_isdst > 0 ? 1 : 0])
#else
#define LUNA_GMTOFF(tm) ((tm).tm_gmtoff)
#define LUNA_ZONE(tm) ((tm).tm_zone)
#endif

/* The native core of @std.time (internals/specs/std-time.md): clocks and
 * sleeping. The API and durations are in time.lua. */

static double read_clock(clockid_t clock) {
    struct timespec ts;
    clock_gettime(clock, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
}

/* now() -> seconds since the epoch, with a fraction */
static int core_now(lua_State *L) {
    lua_pushnumber(L, read_clock(CLOCK_REALTIME));
    return 1;
}

/* monotonic() -> seconds from an arbitrary point, never decreasing */
static int core_monotonic(lua_State *L) {
    lua_pushnumber(L, read_clock(CLOCK_MONOTONIC));
    return 1;
}

/* sleep(seconds) -> true. Interrupted sleeps resume for what is left; the
 * seconds are checked by time.lua. */
static int core_sleep(lua_State *L) {
    double seconds = luaL_checknumber(L, 1);
    struct timespec left;
    double whole = floor(seconds);
    left.tv_sec = (time_t)whole;
    left.tv_nsec = (long)((seconds - whole) * 1e9);
    while (nanosleep(&left, &left) != 0 && errno == EINTR) {
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* The zone of a conversion: "utc", "local" or "offset" (fixed, seconds
 * east of UTC in the next argument). */
enum { ZONE_UTC, ZONE_LOCAL, ZONE_OFFSET };

static int check_zone(lua_State *L, int index, long *offset) {
    static const char *const names[] = {"utc", "local", "offset", NULL};
    int zone = luaL_checkoption(L, index, NULL, names);
    *offset = zone == ZONE_OFFSET ? (long)luaL_checkinteger(L, index + 1) : 0;
    return zone;
}

static void set_int(lua_State *L, const char *key, lua_Number value) {
    lua_pushnumber(L, value);
    lua_setfield(L, -2, key);
}

/* breakdown(t, zone, offset) -> {year, month, day, hour, min, sec, usec,
 * wday, yday, isdst, offset}, zone name | nil, message, code */
static int core_breakdown(lua_State *L) {
    double t = luaL_checknumber(L, 1);
    long offset;
    int zone = check_zone(L, 2, &offset);
    double whole = floor(t);
    double usec = floor((t - whole) * 1e6 + 0.5);
    if (usec >= 1e6) {
        whole += 1;
        usec -= 1e6;
    }
    if (whole > 1e17 || whole < -1e17)
        return luna_std_fail(L, "time.date", "invalid", "time %f out of range", t);
    time_t secs = (time_t)whole;
    struct tm tm;
    struct tm *ok;
    if (zone == ZONE_LOCAL) {
        ok = localtime_r(&secs, &tm);
    } else {
        secs += (time_t)offset;
        ok = gmtime_r(&secs, &tm);
    }
    if (!ok)
        return luna_std_fail(L, "time.date", "invalid", "time %f out of range", t);
    lua_createtable(L, 0, 11);
    set_int(L, "year", (lua_Number)tm.tm_year + 1900);
    set_int(L, "month", tm.tm_mon + 1);
    set_int(L, "day", tm.tm_mday);
    set_int(L, "hour", tm.tm_hour);
    set_int(L, "min", tm.tm_min);
    set_int(L, "sec", tm.tm_sec);
    set_int(L, "usec", usec);
    set_int(L, "wday", tm.tm_wday + 1);
    set_int(L, "yday", tm.tm_yday + 1);
    lua_pushboolean(L, zone == ZONE_LOCAL && tm.tm_isdst > 0);
    lua_setfield(L, -2, "isdst");
    set_int(L, "offset", zone == ZONE_LOCAL ? (lua_Number)LUNA_GMTOFF(tm) : (lua_Number)offset);
    if (zone == ZONE_LOCAL && LUNA_ZONE(tm))
        lua_pushstring(L, LUNA_ZONE(tm));
    else if (zone == ZONE_UTC)
        lua_pushliteral(L, "UTC");
    else
        lua_pushnil(L); /* a fixed offset: time.lua names it */
    return 2;
}

/* compose(year, month, day, hour, min, sec, fraction, zone, offset) -> t
 * | nil, message, code. Out-of-range fields normalize, like mktime. */
static int core_compose(lua_State *L) {
    struct tm tm;
    memset(&tm, 0, sizeof(tm));
    lua_Number year = luaL_checknumber(L, 1);
    if (year < -1e9 || year > 1e9)
        return luna_std_fail(L, "time.from_date", "invalid", "year out of range");
    tm.tm_year = (int)year - 1900;
    tm.tm_mon = (int)luaL_checkinteger(L, 2) - 1;
    tm.tm_mday = (int)luaL_checkinteger(L, 3);
    tm.tm_hour = (int)luaL_checkinteger(L, 4);
    tm.tm_min = (int)luaL_checkinteger(L, 5);
    tm.tm_sec = (int)luaL_checkinteger(L, 6);
    double fraction = luaL_checknumber(L, 7);
    long offset;
    int zone = check_zone(L, 8, &offset);
    time_t secs;
    errno = 0;
    if (zone == ZONE_LOCAL) {
        tm.tm_isdst = -1;
        secs = mktime(&tm);
    } else {
        secs = timegm(&tm);
    }
    if (secs == (time_t)-1 && errno != 0)
        return luna_std_fail(L, "time.from_date", "invalid", "date out of range");
    lua_pushnumber(L, (lua_Number)secs - (lua_Number)offset + fraction);
    return 1;
}

int luaopen_std_time_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"breakdown", core_breakdown},
        {"compose", core_compose},
        {"monotonic", core_monotonic},
        {"now", core_now},
        {"sleep", core_sleep},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
