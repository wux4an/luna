/*
 *  _________________________________
 * / luna/src/std/fs/watch_linux.c   \
 * |                                 |
 * | @std.fs.watch on Linux: inotify |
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

#define _GNU_SOURCE

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"
#include "core.h"

#include "lauxlib.h"

#include <dirent.h>
#include <sys/inotify.h>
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

/* inotify, for fs.watch: watches on directories only, used as a wake-up
 * (fs.lua rescans what it watches). */
#define NOTIFY_TYPE "std.fs.notify"
#define NOTIFY_MASK                                                                                  \
    (IN_CREATE | IN_DELETE | IN_MOVED_FROM | IN_MOVED_TO | IN_CLOSE_WRITE | IN_MODIFY | IN_ATTRIB | \
     IN_DELETE_SELF | IN_MOVE_SELF | IN_ONLYDIR)

typedef struct {
    int fd; /* -1 once closed */
} Notify;

static Notify *check_notify(lua_State *L) {
    Notify *n = (Notify *)luaL_checkudata(L, 1, NOTIFY_TYPE);
    if (n->fd < 0)
        luaL_error(L, "attempt to use a closed watcher");
    return n;
}

/* notify() -> handle | nil, message, code */
int luna_fs_notify(lua_State *L) {
    int fd = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (fd < 0)
        return luna_std_fail_errno(L, "fs.watch", "inotify", errno);
    Notify *n = (Notify *)lua_newuserdata(L, sizeof(Notify));
    n->fd = fd;
    luaL_getmetatable(L, NOTIFY_TYPE);
    lua_setmetatable(L, -2);
    return 1;
}

/* handle:add(dir) -> watch descriptor | nil, message, code */
static int notify_add(lua_State *L) {
    Notify *n = check_notify(L);
    const char *dir = luaL_checkstring(L, 2);
    int wd = inotify_add_watch(n->fd, dir, NOTIFY_MASK);
    if (wd < 0)
        return luna_std_fail_errno(L, "fs.watch", dir, errno);
    lua_pushinteger(L, wd);
    return 1;
}

/* handle:rm(wd): a watch that is already gone is fine */
static int notify_rm(lua_State *L) {
    Notify *n = check_notify(L);
    inotify_rm_watch(n->fd, (int)luaL_checkinteger(L, 2));
    return 0;
}

/* Reads every pending event; returns 1 if there was any. */
static int drain_events(int fd) {
    char buffer[16384] __attribute__((aligned(__alignof__(struct inotify_event))));
    int any = 0;
    for (;;) {
        ssize_t n = read(fd, buffer, sizeof(buffer));
        if (n > 0) {
            any = 1;
            continue;
        }
        if (n < 0 && errno == EINTR)
            continue;
        return any;
    }
}

/* handle:wait(seconds|nil) -> true when events arrived, false on timeout */
static int notify_wait(lua_State *L) {
    Notify *n = check_notify(L);
    int ms = -1;
    if (!lua_isnoneornil(L, 2)) {
        double seconds = luaL_checknumber(L, 2);
        ms = seconds <= 0 ? 0 : seconds > 86400 ? 86400000 : (int)(seconds * 1000 + 0.999);
    }
    if (drain_events(n->fd)) {
        lua_pushboolean(L, 1);
        return 1;
    }
    struct pollfd p = {n->fd, POLLIN, 0};
    int ready;
    do {
        ready = poll(&p, 1, ms);
    } while (ready < 0 && errno == EINTR);
    lua_pushboolean(L, ready > 0 && drain_events(n->fd));
    return 1;
}

/* handle:fd() -> the inotify descriptor (for @std.async to wait on) */
static int notify_fd(lua_State *L) {
    lua_pushinteger(L, check_notify(L)->fd);
    return 1;
}

static int notify_close(lua_State *L) {
    Notify *n = (Notify *)luaL_checkudata(L, 1, NOTIFY_TYPE);
    if (n->fd >= 0) {
        close(n->fd);
        n->fd = -1;
    }
    return 0;
}

void luna_fs_notify_register(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"add", notify_add}, {"close", notify_close}, {"fd", notify_fd},
        {"rm", notify_rm},   {"wait", notify_wait},   {NULL, NULL},
    };
    luaL_newmetatable(L, NOTIFY_TYPE);
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, notify_close);
    lua_setfield(L, -2, "__gc");
    lua_pop(L, 1);
}

const char *luna_fs_notify_backend(void) {
    return "inotify";
}
