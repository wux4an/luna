/*
 *  __________________________________
 * / luna/src/std/process/core.h      \
 * |                                  |
 * | @std.process: the module's entry |
 * |                                  |
 * | License: MPL 2.0                 |
 * |                                  |
 * \ Copyright (c) 2026 wux4an        /
 *  ----------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_PROCESS_CORE_H
#define LUNA_STD_PROCESS_CORE_H

#include "lua.h"

/* The core of @std.process, one implementation per kind of system: spawn_posix.c (Linux and macOS) and
 * spawn_windows.c (internals/specs/native-per-os.md). It builds the module's table; native.c is the module's
 * entry (luaopen_std_process_native). */
int luna_process_core_open(lua_State *L);

#endif
