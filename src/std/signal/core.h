/*
 *  _________________________________
 * / luna/src/std/signal/core.h      \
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

#ifndef LUNA_STD_SIGNAL_CORE_H
#define LUNA_STD_SIGNAL_CORE_H

#include "lua.h"

/* The core of @std.signal, one implementation per kind of system: signal_posix.c (Linux and macOS) and
 * signal_windows.c (internals/specs/native-per-os.md). It builds the module's table; native.c is the module's
 * entry (luaopen_std_signal_native). */
int luna_signal_core_open(lua_State *L);

#endif
