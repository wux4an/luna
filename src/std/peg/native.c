/*
 *  ____________________________________
 * / luna/src/std/peg/native.c          \
 * |                                    |
 * | @std.peg core: LPeg 1.1 and its re |
 * | module                             |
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

#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

/* LPeg's re module (re.lua, fetched with LPeg, unchanged) as bytes, so a
 * binary never reads it from disk (scripts/xmake/lpeg.lua writes it). */
#include "re_lua.h"

int luaopen_lpeg(lua_State *L);

/* Saves t[key] (on the stack) so it can be put back after luaopen_lpeg. */
static void save(lua_State *L, int t, const char *key) {
    lua_getfield(L, t, key);
}

static void restore(lua_State *L, int t, const char *key, int saved) {
    lua_pushvalue(L, saved);
    lua_setfield(L, t, key);
}

/* LPeg 1.1 as @std.peg's core: luaopen_lpeg, without the global `lpeg`
 * and the package.loaded.lpeg entry that Lua 5.1's luaL_register leaves
 * (both are put back as they were); `re_source` holds re.lua. */
int luaopen_std_peg_native(lua_State *L) {
    lua_getfield(L, LUA_REGISTRYINDEX, "_LOADED");
    int loaded = lua_gettop(L);
    save(L, LUA_GLOBALSINDEX, "lpeg");
    int global = lua_gettop(L);
    save(L, loaded, "lpeg");
    int entry = lua_gettop(L);
    luaopen_lpeg(L);
    int lib = lua_gettop(L);
    restore(L, LUA_GLOBALSINDEX, "lpeg", global);
    restore(L, loaded, "lpeg", entry);
    lua_pushlstring(L, luna_re_lua, sizeof luna_re_lua);
    lua_setfield(L, lib, "re_source");
    return 1;
}
