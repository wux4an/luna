/*
 *  _____________________________________
 * / luna/src/std/http/h2.c              \
 * |                                     |
 * | @std.http core: HTTP/2 over nghttp2 |
 * |                                     |
 * | License: MPL 2.0                    |
 * |                                     |
 * \ Copyright (c) 2026 wux4an           /
 *  -------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "lauxlib.h"
#include "nghttp2/nghttp2.h"

/* @std.http.native.h2: HTTP/2 over nghttp2 (docs/specs/std-http.md). */

static int h2_library_version(lua_State *L) {
    lua_pushstring(L, nghttp2_version(0)->version_str);
    return 1;
}

int luaopen_std_http_native_h2(lua_State *L) {
    static const luaL_Reg functions[] = {{"version", h2_library_version}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
