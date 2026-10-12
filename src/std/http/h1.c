/*
 *  ______________________________________
 * / luna/src/std/http/h1.c               \
 * |                                      |
 * | @std.http core: HTTP/1.x over llhttp |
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
#include "llhttp.h"

/* @std.http.native.h1: HTTP/1.x on the wire over llhttp
 * (docs/specs/std-http.md). */

static int h1_library_version(lua_State *L) {
    lua_pushfstring(L, "%d.%d.%d", LLHTTP_VERSION_MAJOR, LLHTTP_VERSION_MINOR, LLHTTP_VERSION_PATCH);
    return 1;
}

int luaopen_std_http_native_h1(lua_State *L) {
    static const luaL_Reg functions[] = {{"version", h1_library_version}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
