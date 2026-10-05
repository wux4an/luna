/*
 *  ____________________________________
 * / luna/src/std/pattern/native.c      \
 * |                                    |
 * | @std.pattern core: the shared glob |
 * | matcher (std/glob.h)               |
 * |                                    |
 * | License: MPL 2.0                   |
 * |                                    |
 * \ Copyright (c) 2026 wux4an          /
 *  ------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/glob.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

/* check(glob) -> nil | what is wrong */
static int c_check(lua_State *L) {
    const char *problem = luna_glob_check(luaL_checkstring(L, 1));
    if (problem)
        lua_pushstring(L, problem);
    else
        lua_pushnil(L);
    return 1;
}

static int push_alternative(const char *text, size_t length, void *data) {
    lua_State *L = (lua_State *)data;
    lua_pushlstring(L, text, length);
    lua_rawseti(L, -2, (int)lua_objlen(L, -2) + 1);
    return 0;
}

/* expand(glob) -> {alternatives} | nil, message (a checked pattern) */
static int c_expand(lua_State *L) {
    const char *glob = luaL_checkstring(L, 1);
    lua_newtable(L);
    int status = luna_glob_expand(glob, push_alternative, L);
    if (status == -1) {
        lua_pushnil(L);
        lua_pushfstring(L, "more than %d alternatives", LUNA_GLOB_MAX_EXPANSIONS);
        return 2;
    }
    if (status != 0)
        return luaL_error(L, "pattern: out of memory");
    return 1;
}

/* match_path(glob without braces, path, flags) -> boolean */
static int c_match_path(lua_State *L) {
    int result = luna_glob_match_path(luaL_checkstring(L, 1), luaL_checkstring(L, 2), (int)luaL_optinteger(L, 3, 0));
    if (result < 0)
        return luaL_error(L, "pattern: out of memory");
    lua_pushboolean(L, result);
    return 1;
}

int luaopen_std_pattern_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"check", c_check},
        {"expand", c_expand},
        {"match_path", c_match_path},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    lua_pushinteger(L, LUNA_GLOB_PERIOD);
    lua_setfield(L, -2, "PERIOD");
    lua_pushinteger(L, LUNA_GLOB_CASEFOLD);
    lua_setfield(L, -2, "CASEFOLD");
    return 1;
}
