/*
 *  _____________________________________
 * / luna/src/std/http/native.c          \
 * |                                     |
 * | @std.http core: the module's native |
 * | entry                               |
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

/* The core of @std.http (internals/specs/std-http.md): its parts do the work,
 * one per protocol piece (h1.c over llhttp, h2.c over nghttp2…:
 * @std.http.native.<part>), so a binary carries only the parts its modules
 * require. The core itself holds nothing; it is the module's native entry. */

int luaopen_std_http_native(lua_State *L) {
    lua_newtable(L);
    return 1;
}
