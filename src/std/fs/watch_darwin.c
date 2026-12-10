/*
 *  _________________________________
 * / luna/src/std/fs/watch_darwin.c  \
 * |                                 |
 * | @std.fs.watch on macOS: polling |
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

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"
#include "core.h"

#include "lauxlib.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

/* No system notifications here (macOS): fs.watch polls, as it does whenever notify() fails. */
int luna_fs_notify(lua_State *L) {
    return luna_std_fail(L, "fs.watch", "unsupported", "the system's notifications are not used on this platform");
}

void luna_fs_notify_register(lua_State *L) {
    (void)L;
}

const char *luna_fs_notify_backend(void) {
    return NULL;
}
