/*
 *  __________________________________
 * / luna/src/std/process/native.c    \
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

#include "core.h"

#include "lua.h"

/* @std.process's core (the system's part is spawn_posix.c or spawn_windows.c). */
int luaopen_std_process_native(lua_State *L) {
    return luna_process_core_open(L);
}
