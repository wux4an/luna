/*
 *  _________________________________
 * / luna/src/std/signal/native.c    \
 * |                                 |
 * | @std.signal: the module's entry |
 * |                                 |
 * | License: MPL 2.0                |
 * |                                 |
 * \ Copyright (c) 2026 wux4an       /
 *  ---------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "core.h"

#include "lua.h"

/* @std.signal's core (the system's part is signal_posix.c or signal_windows.c). */
int luaopen_std_signal_native(lua_State *L) {
    return luna_signal_core_open(L);
}
