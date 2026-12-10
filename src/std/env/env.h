/*
 *  ________________________________
 * / luna/src/std/env/env.h         \
 * |                                |
 * | @std.env: what asks the system |
 * |                                |
 * | License: MPL 2.0               |
 * |                                |
 * \ Copyright (c) 2026 wux4an      /
 *  --------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_ENV_H
#define LUNA_STD_ENV_H

#include "lua.h"

/* What @std.env asks of the system, one implementation per kind of system (env_posix.c, env_windows.c;
 * internals/specs/native-per-os.md). native.c binds the rest. */

/* Sets a variable (value NULL: removes it). 0, or -1 with errno set. */
int luna_env_put(const char *name, const char *value);
/* Adds all, cpus, executable, gid, hostname, passwd, pid, ppid and uid (and get, on Windows, where the
 * environment block holds empty values the C library cannot) to the table on top of the stack. */
void luna_env_register(lua_State *L);

#endif
