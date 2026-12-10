/*
 *  _______________________________________
 * / luna/src/std/net/interfaces_windows.c \
 * |                                       |
 * | @std.net interfaces on Windows        |
 * |                                       |
 * | License: MPL 2.0                      |
 * |                                       |
 * \ Copyright (c) 2026 wux4an             /
 *  ---------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <ws2tcpip.h>
#include <iphlpapi.h>
#include <windows.h>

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

/* interfaces() on Windows: GetAdaptersAddresses; the name is the one if_nametoindex takes back. */
int luna_net_interfaces(lua_State *L) {
    ULONG size = 32768;
    IP_ADAPTER_ADDRESSES *list = NULL;
    ULONG status = ERROR_BUFFER_OVERFLOW;
    for (int tries = 0; tries < 4 && status == ERROR_BUFFER_OVERFLOW; ++tries) {
        free(list);
        list = (IP_ADAPTER_ADDRESSES *)malloc(size);
        if (!list)
            return luaL_error(L, "net.interfaces: out of memory");
        status = GetAdaptersAddresses(AF_UNSPEC, GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER,
                                      NULL, list, &size);
    }
    if (status != NO_ERROR) {
        free(list);
        return interfaces_fail(L, EIO);
    }
    lua_newtable(L);
    int count = 0;
    for (IP_ADAPTER_ADDRESSES *a = list; a; a = a->Next) {
        char name[IF_NAMESIZE + 1];
        if (!if_indextoname(a->IfIndex ? a->IfIndex : a->Ipv6IfIndex, name))
            snprintf(name, sizeof name, "%lu", (unsigned long)a->IfIndex);
        lua_createtable(L, 0, 4);
        lua_pushstring(L, name);
        lua_setfield(L, -2, "name");
        lua_pushboolean(L, a->OperStatus == IfOperStatusUp);
        lua_setfield(L, -2, "up");
        lua_pushboolean(L, a->IfType == IF_TYPE_SOFTWARE_LOOPBACK);
        lua_setfield(L, -2, "loopback");
        lua_newtable(L);
        int n = 0;
        for (IP_ADAPTER_UNICAST_ADDRESS *u = a->FirstUnicastAddress; u; u = u->Next) {
            const struct sockaddr *sa = u->Address.lpSockaddr;
            if (!sa || (sa->sa_family != AF_INET && sa->sa_family != AF_INET6))
                continue;
            lua_createtable(L, 2, 0);
            if (sa->sa_family == AF_INET)
                lua_pushlstring(L, (const char *)&((const struct sockaddr_in *)sa)->sin_addr, 4);
            else
                lua_pushlstring(L, (const char *)&((const struct sockaddr_in6 *)sa)->sin6_addr, 16);
            lua_rawseti(L, -2, 1);
            lua_pushinteger(L, u->OnLinkPrefixLength);
            lua_rawseti(L, -2, 2);
            lua_rawseti(L, -2, ++n);
        }
        lua_setfield(L, -2, "addresses");
        lua_rawseti(L, -2, ++count);
    }
    free(list);
    return 1;
}

void luna_net_interfaces_register(lua_State *L) {
    (void)L;
}
