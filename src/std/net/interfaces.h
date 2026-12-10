/*
 *  _______________________________
 * / luna/src/std/net/interfaces.h \
 * |                               |
 * | @std.net: interfaces()        |
 * |                               |
 * | License: MPL 2.0              |
 * |                               |
 * \ Copyright (c) 2026 wux4an     /
 *  -------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_NET_INTERFACES_H
#define LUNA_STD_NET_INTERFACES_H

#include "lua.h"

/* net.interfaces(), one implementation per kind of system (interfaces_posix.c: getifaddrs, interfaces_windows.c:
 * GetAdaptersAddresses; internals/specs/native-per-os.md). */

/* interfaces() -> {{name, up, loopback, addresses = {{bytes, prefix}, ...}}, ...} | nil, reason, code */
int luna_net_interfaces(lua_State *L);
/* Registers what the call needs (the type that frees getifaddrs' list). */
void luna_net_interfaces_register(lua_State *L);

#endif
