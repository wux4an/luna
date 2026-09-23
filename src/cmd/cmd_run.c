/*
 *  ___________________________
 * / luna/src/cmd/cmd_run.c    \
 * |                           |
 * | luna run command          |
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

#include "cmd/cmd_run.h"

#include "std/std.h"

#include "lauxlib.h"
#include "lualib.h"

#include <stdio.h>

/* Adds a traceback to the error message, like lua.c. */
static int traceback(lua_State *L) {
    lua_getfield(L, LUA_GLOBALSINDEX, "debug");
    lua_getfield(L, -1, "traceback");
    lua_pushvalue(L, 1);
    lua_pushinteger(L, 2);
    lua_call(L, 2, 1);
    return 1;
}

int cmd_run(int argc, const char **argv) {
    if (argc < 1) {
        fputs("usage: luna run <script.lua> [arguments]\n", stderr);
        return 1;
    }

    lua_State *L = luaL_newstate();
    if (!L) {
        fputs("luna: out of memory for the Lua state\n", stderr);
        return 1;
    }
    luaL_openlibs(L);
    luna_std_preload(L);

    /* arg[0] = script, arg[1..] = arguments, as in lua.c. */
    lua_createtable(L, argc - 1, 1);
    for (int i = 0; i < argc; ++i) {
        lua_pushstring(L, argv[i]);
        lua_rawseti(L, -2, i);
    }
    lua_setglobal(L, "arg");

    lua_pushcfunction(L, traceback);
    int status = luaL_loadfile(L, argv[0]);
    if (status == 0) {
        for (int i = 1; i < argc; ++i)
            lua_pushstring(L, argv[i]);
        status = lua_pcall(L, argc - 1, 0, 1);
    }
    if (status != 0) {
        const char *message = lua_tostring(L, -1);
        fprintf(stderr, "luna: %s\n", message ? message : "(error without a message)");
    }
    lua_close(L);
    return status == 0 ? 0 : 1;
}
