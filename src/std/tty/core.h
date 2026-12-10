/*
 *  ______________________________
 * / luna/src/std/tty/core.h      \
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

#ifndef LUNA_STD_TTY_CORE_H
#define LUNA_STD_TTY_CORE_H

#include "lua.h"

/* The core of @std.tty, one implementation per kind of system: tty_posix.c (Linux and macOS) and
 * tty_windows.c (internals/specs/native-per-os.md). It builds the module's table; native.c is the module's
 * entry (luaopen_std_tty_native). */
int luna_tty_core_open(lua_State *L);

#endif
