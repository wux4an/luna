/*
 *  ________________________________________
 * / luna/src/std/net/interfaces_posix.c    \
 * |                                        |
 * | @std.net interfaces on Linux and macOS |
 * |                                        |
 * | License: MPL 2.0                       |
 * |                                        |
 * \ Copyright (c) 2026 wux4an              /
 *  ----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#define _GNU_SOURCE

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"
#include "interfaces.h"

#include "lauxlib.h"
#include "lua.h"

#include <ctype.h>
#include <errno.h>
#include <stddef.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netdb.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

/* The error convention for an errno, as native.c's `fail` writes it: the reason in lower case, the code of the errno. */
static int interfaces_fail(lua_State *L, int err) {
    char reason[128];
    snprintf(reason, sizeof reason, "%s", strerror(err));
    if (reason[0] && reason[1] && isupper((unsigned char)reason[0]) && !isupper((unsigned char)reason[1]))
        reason[0] = (char)tolower((unsigned char)reason[0]);
    lua_pushnil(L);
    lua_pushstring(L, reason);
    lua_pushstring(L, luna_std_errno_code(err));
    return 3;
}

/* The number of leading one bits of a netmask. */
static int prefix_of(const unsigned char *mask, size_t size) {
    int bits = 0;
    for (size_t i = 0; i < size; ++i) {
        for (int b = 7; b >= 0 && (mask[i] >> b) & 1; --b)
            ++bits;
        if (mask[i] != 0xff)
            break;
    }
    return bits;
}

/* interfaces() -> {{name, up, loopback, addresses = {{bytes, prefix}, ...}}, ...}
 * | nil, reason, code (getifaddrs; one entry per interface, in its order). */
#define IFADDRS_TYPE "std.net.ifaddrs"

static int ifaddrs_gc(lua_State *L) {
    struct ifaddrs **list = (struct ifaddrs **)luaL_checkudata(L, 1, IFADDRS_TYPE);
    if (*list) {
        freeifaddrs(*list);
        *list = NULL;
    }
    return 0;
}

int luna_net_interfaces(lua_State *L) {
    /* The list is held by a userdata that frees it when collected: a Lua
     * allocation that fails below cannot leak it. */
    struct ifaddrs **guard = (struct ifaddrs **)lua_newuserdata(L, sizeof *guard);
    *guard = NULL;
    luaL_getmetatable(L, IFADDRS_TYPE);
    lua_setmetatable(L, -2);
    struct ifaddrs *list;
    if (getifaddrs(&list) != 0)
        return interfaces_fail(L, errno);
    *guard = list;
    lua_newtable(L);
    int count = 0;
    for (struct ifaddrs *ifa = list; ifa; ifa = ifa->ifa_next) {
        /* The interface's entry: found by name, or a new one. */
        int at = 0;
        for (int i = 1; i <= count && !at; ++i) {
            lua_rawgeti(L, -1, i);
            lua_getfield(L, -1, "name");
            if (strcmp(lua_tostring(L, -1), ifa->ifa_name) == 0)
                at = i;
            lua_pop(L, 2);
        }
        if (!at) {
            at = ++count;
            lua_createtable(L, 0, 4);
            lua_pushstring(L, ifa->ifa_name);
            lua_setfield(L, -2, "name");
            lua_pushboolean(L, (ifa->ifa_flags & IFF_UP) != 0);
            lua_setfield(L, -2, "up");
            lua_pushboolean(L, (ifa->ifa_flags & IFF_LOOPBACK) != 0);
            lua_setfield(L, -2, "loopback");
            lua_newtable(L);
            lua_setfield(L, -2, "addresses");
            lua_rawseti(L, -2, at);
        }
        if (!ifa->ifa_addr || (ifa->ifa_addr->sa_family != AF_INET && ifa->ifa_addr->sa_family != AF_INET6))
            continue;
        const void *bytes, *mask = NULL;
        size_t size;
        if (ifa->ifa_addr->sa_family == AF_INET) {
            bytes = &((struct sockaddr_in *)ifa->ifa_addr)->sin_addr;
            if (ifa->ifa_netmask)
                mask = &((struct sockaddr_in *)ifa->ifa_netmask)->sin_addr;
            size = 4;
        } else {
            bytes = &((struct sockaddr_in6 *)ifa->ifa_addr)->sin6_addr;
            if (ifa->ifa_netmask)
                mask = &((struct sockaddr_in6 *)ifa->ifa_netmask)->sin6_addr;
            size = 16;
        }
        lua_rawgeti(L, -1, at);
        lua_getfield(L, -1, "addresses");
        lua_createtable(L, 2, 0);
        lua_pushlstring(L, (const char *)bytes, size);
        lua_rawseti(L, -2, 1);
        lua_pushinteger(L, mask ? prefix_of((const unsigned char *)mask, size) : (int)size * 8);
        lua_rawseti(L, -2, 2);
        lua_rawseti(L, -2, (int)lua_objlen(L, -2) + 1);
        lua_pop(L, 2);
    }
    freeifaddrs(list);
    *guard = NULL;
    return 1;
}


/* Registers the type that frees the list getifaddrs made. */
void luna_net_interfaces_register(lua_State *L) {
    luaL_newmetatable(L, IFADDRS_TYPE);
    lua_pushcfunction(L, ifaddrs_gc);
    lua_setfield(L, -2, "__gc");
    lua_pop(L, 1);
}
