/*
 *  __________________________________
 * / luna/src/std/fs/core.h           \
 * |                                  |
 * | @std.fs: what differs per system |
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

#ifndef LUNA_STD_FS_CORE_H
#define LUNA_STD_FS_CORE_H

#include "lua.h"

/* The parts of @std.fs that differ per system (internals/specs/native-per-os.md); native.c binds the rest.
 *
 * Named pipes (fifo_posix.c: mkfifo(2) files, fifo_windows.c: \\.\pipe\luna-bridge-... pipes). */
/* Registers the FIFO type and adds mkfifo and fifo_open to the module's table on top of the stack. */
void luna_fs_fifo_register(lua_State *L);
/* Lets go of the pipe of a FIFO about to be removed (Windows; nothing elsewhere). */
int luna_fs_fifo_unpin(const char *path);

/* fs.watch's system notifications (watch_linux.c: inotify, watch_darwin.c: none, watch_windows.c:
 * ReadDirectoryChangesW). notify() -> a notifier | nil, message, code. */
int luna_fs_notify(lua_State *L);
/* Registers the notifier's type. */
void luna_fs_notify_register(lua_State *L);
/* The name the module reports as `notify_backend`, or NULL when the system has none. */
const char *luna_fs_notify_backend(void);

#endif
