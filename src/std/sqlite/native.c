/*
 *  ______________________________________
 * / luna/src/std/sqlite/native.c         \
 * |                                      |
 * | @std.sqlite core: SQLite connections |
 * | and statements                       |
 * |                                      |
 * | License: MPL 2.0                     |
 * |                                      |
 * \ Copyright (c) 2026 wux4an            /
 *  --------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "lauxlib.h"

#include "sqlite3.h"

/* The core of @std.sqlite (docs/specs/std-sqlite.md): SQLite's
 * amalgamation (deps/sqlite/) behind connections and statements. */

/* version() -> "3.54.0" */
static int sqlite_version(lua_State *L) {
    lua_pushstring(L, sqlite3_libversion());
    return 1;
}

int luaopen_std_sqlite_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"version", sqlite_version},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
