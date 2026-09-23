/*
 *  ___________________________
 * / luna/src/std/std.c        \
 * |                           |
 * | @std module registry      |
 * |                           |
 * | License: MPL 2.0          |
 * |                           |
 * \ Copyright (c) 2026 wux4an /
 *  ---------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "std/cc.h"

#include "lauxlib.h"

void luna_std_preload(lua_State *L) {
    static const luaL_Reg modules[] = {
        {"@std.cc", luaopen_std_cc},
        {NULL, NULL},
    };
    lua_getglobal(L, "package");
    lua_getfield(L, -1, "preload");
    for (const luaL_Reg *m = modules; m->name; ++m) {
        lua_pushcfunction(L, m->func);
        lua_setfield(L, -2, m->name);
    }
    lua_pop(L, 2);
}
