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

#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <math.h>
#include <time.h>

/* The native core of @std.time (docs/specs/std-time.md): clocks and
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

int luaopen_std_time_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"monotonic", core_monotonic},
        {"now", core_now},
        {"sleep", core_sleep},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
