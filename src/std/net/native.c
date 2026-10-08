/*
 *  ____________________________________
 * / luna/src/std/net/native.c          \
 * |                                    |
 * | @std.net core: sockets, waits, DNS |
 * | threads, addresses                 |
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

#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

#include <arpa/inet.h>
#include <string.h>

/* The native core of @std.net (docs/specs/std-net.md): sockets, waits,
 * DNS threads and address conversions. The API is net.lua. */

/* pton(text) -> 4 or 16 bytes | nil: inet_pton, IPv4 first. */
static int c_pton(lua_State *L) {
    const char *text = luaL_checkstring(L, 1);
    unsigned char bytes[16];
    if (inet_pton(AF_INET, text, bytes) == 1) {
        lua_pushlstring(L, (const char *)bytes, 4);
        return 1;
    }
    if (inet_pton(AF_INET6, text, bytes) == 1) {
        lua_pushlstring(L, (const char *)bytes, 16);
        return 1;
    }
    lua_pushnil(L);
    return 1;
}

int luaopen_std_net_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"pton", c_pton},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
