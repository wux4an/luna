/*
 *  ______________________________
 * / luna/src/std/tty/native.c    \
 * |                              |
 * | @std.tty: the module's entry |
 * |                              |
 * | License: MPL 2.0             |
 * |                              |
 * \ Copyright (c) 2026 wux4an    /
 *  ------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "core.h"

#include "lua.h"

/* @std.tty's core (the system's part is tty_posix.c or tty_windows.c). */
int luaopen_std_tty_native(lua_State *L) {
    return luna_tty_core_open(L);
}
