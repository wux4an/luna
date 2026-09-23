/*
 *  ____________________________
 * / luna/src/runtime/runtime.c \
 * |                            |
 * | Shared runtime entry       |
 * |                            |
 * | License: MPL 2.0           |
 * |                            |
 * \ Copyright (c) 2026 wux4an  /
 *  ----------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "runtime.h"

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

int luna_runtime_main(const char *progname, int argc, const char **argv,
                      luna_preload_fn preload, luna_load_fn load, void *data) {
    lua_State *L = luaL_newstate();
    if (!L) {
        fprintf(stderr, "%s: out of memory for the Lua state\n", progname);
        return 1;
    }
    luaL_openlibs(L);
    if (preload)
        preload(L);

    lua_createtable(L, argc - 1, 1);
    for (int i = 0; i < argc; ++i) {
        lua_pushstring(L, argv[i]);
        lua_rawseti(L, -2, i);
    }
    lua_setglobal(L, "arg");

    lua_pushcfunction(L, traceback);
    int status = load(L, data);
    if (status == 0) {
        for (int i = 1; i < argc; ++i)
            lua_pushstring(L, argv[i]);
        status = lua_pcall(L, argc - 1, 0, 1);
    }
    if (status != 0) {
        const char *message = lua_tostring(L, -1);
        fprintf(stderr, "%s: %s\n", progname, message ? message : "(error without a message)");
    }
    lua_close(L);
    return status == 0 ? 0 : 1;
}
