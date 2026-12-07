/*
 *  _______________________________________
 * / luna/src/std/datetime/native.c        \
 * |                                       |
 * | @std.datetime core: IANA zones (TZif) |
 * | embedded at build time                |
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

#include "std/std.h"
#include "std/winposix.h"

#include "lauxlib.h"
#include "lua.h"

#include "tzdata.h"

#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static uint32_t be32(const unsigned char *p) {
    return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
}

static int64_t be64(const unsigned char *p) {
    return (int64_t)((uint64_t)be32(p) << 32 | be32(p + 4));
}

static int compare_name(const void *key, const void *entry) {
    return strcmp((const char *)key, *(const char *const *)entry);
}

/* names() -> {"Africa/Abidjan", ...}: every zone, sorted. */
static int c_names(lua_State *L) {
    lua_createtable(L, LUNA_TZDATA_ZONES, 0);
    for (int i = 0; i < LUNA_TZDATA_ZONES; ++i) {
        lua_pushstring(L, luna_tzdata_index[i].name);
        lua_rawseti(L, -2, i + 1);
    }
    return 1;
}

/* Pushes {times = {...}, types = {...}, infos = {{offset, dst, abbr}...},
 * footer = "..."} for TZif data (version 2 or later: the 64-bit part), or
 * returns 0 when it is malformed. */
static int push_tzif(lua_State *L, const unsigned char *p, size_t n) {
    if (n < 44 || memcmp(p, "TZif", 4) != 0 || p[4] < '2')
        return 0;
    /* Skip the version 1 part (32-bit times). */
    uint32_t isut = be32(p + 20), isstd = be32(p + 24), leap = be32(p + 28), timecnt = be32(p + 32),
             typecnt = be32(p + 36), charcnt = be32(p + 40);
    size_t skip = 44 + (size_t)timecnt * 5 + (size_t)typecnt * 6 + charcnt + (size_t)leap * 8 + isstd + isut;
    if (skip + 44 > n)
        return 0;
    p += skip, n -= skip;
    if (memcmp(p, "TZif", 4) != 0)
        return 0;
    isut = be32(p + 20), isstd = be32(p + 24), leap = be32(p + 28), timecnt = be32(p + 32);
    typecnt = be32(p + 36), charcnt = be32(p + 40);
    size_t size = 44 + (size_t)timecnt * 9 + (size_t)typecnt * 6 + charcnt + (size_t)leap * 12 + isstd + isut;
    if (size > n || typecnt == 0)
        return 0;
    const unsigned char *times = p + 44, *idx = times + (size_t)timecnt * 8, *types = idx + timecnt;
    const char *chars = (const char *)(types + (size_t)typecnt * 6);

    lua_createtable(L, 0, 4);
    lua_createtable(L, (int)timecnt, 0);
    for (uint32_t i = 0; i < timecnt; ++i) {
        lua_pushnumber(L, (lua_Number)be64(times + (size_t)i * 8));
        lua_rawseti(L, -2, (int)i + 1);
    }
    lua_setfield(L, -2, "times");
    lua_createtable(L, (int)timecnt, 0);
    for (uint32_t i = 0; i < timecnt; ++i) {
        if (idx[i] >= typecnt)
            return 0;
        lua_pushinteger(L, idx[i] + 1);
        lua_rawseti(L, -2, (int)i + 1);
    }
    lua_setfield(L, -2, "types");
    lua_createtable(L, (int)typecnt, 0);
    for (uint32_t i = 0; i < typecnt; ++i) {
        const unsigned char *t = types + (size_t)i * 6;
        uint32_t abbr = t[5];
        if (abbr >= charcnt)
            return 0;
        lua_createtable(L, 0, 3);
        lua_pushinteger(L, (int32_t)be32(t));
        lua_setfield(L, -2, "offset");
        lua_pushboolean(L, t[4]);
        lua_setfield(L, -2, "dst");
        lua_pushstring(L, chars + abbr);
        lua_setfield(L, -2, "abbr");
        lua_rawseti(L, -2, (int)i + 1);
    }
    lua_setfield(L, -2, "infos");
    /* The footer: "\n<POSIX TZ string>\n" after the data. */
    const char *footer = (const char *)p + size;
    size_t left = n - size;
    if (left >= 2 && footer[0] == '\n') {
        const char *end = memchr(footer + 1, '\n', left - 1);
        if (end)
            lua_pushlstring(L, footer + 1, (size_t)(end - footer - 1));
        else
            lua_pushliteral(L, "");
    } else {
        lua_pushliteral(L, "");
    }
    lua_setfield(L, -2, "footer");
    return 1;
}

/* zone(name) -> zone data | nil: a zone of the embedded tzdata. */
static int c_zone(lua_State *L) {
    const char *name = luaL_checkstring(L, 1);
    const char *const *found = bsearch(name, &luna_tzdata_index[0].name, LUNA_TZDATA_ZONES,
                                       sizeof luna_tzdata_index[0], compare_name);
    if (!found)
        return 0;
    size_t i = (size_t)((const char *)found - (const char *)&luna_tzdata_index[0].name) / sizeof luna_tzdata_index[0];
    if (!push_tzif(L, luna_tzdata_blob + luna_tzdata_index[i].offset, luna_tzdata_index[i].length))
        return luaL_error(L, "datetime: malformed zone data for %s", name);
    return 1;
}

/* local_name() -> the name of the system's zone (from /etc/localtime's
 * link into a zoneinfo directory), or nil. */
static int c_local_name(lua_State *L) {
    char target[PATH_MAX];
    ssize_t n = readlink("/etc/localtime", target, sizeof target - 1);
    if (n <= 0)
        return 0;
    target[n] = '\0';
    const char *at = strstr(target, "zoneinfo/");
    if (!at)
        return 0;
    lua_pushstring(L, at + strlen("zoneinfo/"));
    return 1;
}

int luaopen_std_datetime_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"zone", c_zone},
        {"names", c_names},
        {"local_name", c_local_name},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    lua_pushliteral(L, LUNA_TZDATA_VERSION);
    lua_setfield(L, -2, "tzdata_version");
    return 1;
}
