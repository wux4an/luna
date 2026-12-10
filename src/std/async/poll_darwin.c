/*
 *  ______________________________________
 * / luna/src/std/async/poll_darwin.c     \
 * |                                      |
 * | @std.async's poller on macOS: kqueue |
 * |                                      |
 * | License: MPL 2.0                     |
 * |                                      |
 * \ Copyright (c) 2026 wux4an            /
 *  --------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"
#include "poll.h"

#include "lauxlib.h"
#include "lua.h"

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/time.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

/* The event loop's poller on macOS: kqueue, level-triggered. The scheduler keeps, per descriptor, what it waits
 * for (read, write or both); kqueue has a filter per kind of event, so what is registered is kept here. */

#define MAX_EVENTS 256

typedef struct {
    int fd;
    /* what is registered for each descriptor (1 read, 2 write) */
    unsigned char *registered;
    int capacity;
} Poller;

static Poller *check_poller(lua_State *L) {
    Poller *p = luaL_checkudata(L, 1, LUNA_ASYNC_POLLER);
    if (p->fd < 0)
        luaL_error(L, "async: the poller is closed");
    return p;
}

/* poller() -> a poller */
int luna_async_poller_new(lua_State *L) {
    Poller *p = lua_newuserdata(L, sizeof *p);
    memset(p, 0, sizeof *p);
    p->fd = kqueue();
    if (p->fd < 0)
        return luna_std_fail_errno(L, "async.poller", "kqueue", errno);
    fcntl(p->fd, F_SETFD, FD_CLOEXEC);
    luaL_getmetatable(L, LUNA_ASYNC_POLLER);
    lua_setmetatable(L, -2);
    return 1;
}

int luna_async_poller_close(lua_State *L) {
    Poller *p = luaL_checkudata(L, 1, LUNA_ASYNC_POLLER);
    if (p->fd >= 0)
        close(p->fd);
    p->fd = -1;
    free(p->registered);
    p->registered = NULL;
    p->capacity = 0;
    return 0;
}

/* poller:set(fd, read, write) -> true | nil, message, code. Both false:
 * the descriptor is no longer watched. */
int luna_async_poller_set(lua_State *L) {
    Poller *p = check_poller(L);
    int fd = (int)luaL_checkinteger(L, 2);
    int read = lua_toboolean(L, 3), write = lua_toboolean(L, 4);
    if (fd < 0)
        return luna_std_fail_errno(L, "async", "kevent", EBADF);
    if (fd >= p->capacity) {
        int capacity = p->capacity ? p->capacity : 64;
        while (capacity <= fd)
            capacity *= 2;
        unsigned char *grown = realloc(p->registered, (size_t)capacity);
        if (!grown)
            return luaL_error(L, "async: out of memory");
        memset(grown + p->capacity, 0, (size_t)(capacity - p->capacity));
        p->registered = grown;
        p->capacity = capacity;
    }
    unsigned char have = p->registered[fd], want = (unsigned char)((read ? 1 : 0) | (write ? 2 : 0));
    struct kevent changes[2];
    int n = 0;
    /* Each filter is added or removed by itself: what changes between `have` and `want`. */
    if ((have ^ want) & 1)
        EV_SET(&changes[n++], (uintptr_t)fd, EVFILT_READ, (want & 1) ? EV_ADD : EV_DELETE, 0, 0, NULL);
    if ((have ^ want) & 2)
        EV_SET(&changes[n++], (uintptr_t)fd, EVFILT_WRITE, (want & 2) ? EV_ADD : EV_DELETE, 0, 0, NULL);
    for (int i = 0; i < n; ++i) {
        if (kevent(p->fd, &changes[i], 1, NULL, 0, NULL) != 0) {
            /* A descriptor already closed is no longer watched by the kernel. */
            if (changes[i].flags == EV_DELETE && (errno == EBADF || errno == ENOENT))
                continue;
            return luna_std_fail_errno(L, "async", "kevent", errno);
        }
    }
    p->registered[fd] = want;
    lua_pushboolean(L, 1);
    return 1;
}

/* poller:wait(timeout) -> {fd, ...}, {"r" | "w" | "rw", ...}. timeout in
 * seconds, negative: until an event. A hang-up or an error counts as both
 * readable and writable: the next read or write reports it. */
int luna_async_poller_wait(lua_State *L) {
    Poller *p = check_poller(L);
    lua_Number timeout = luaL_checknumber(L, 2);
    struct kevent events[MAX_EVENTS];
    struct timespec limit, *wait = NULL;
    if (timeout >= 0) {
        lua_Number ms = (lua_Number)(long long)(timeout * 1000 + 0.999);
        limit.tv_sec = (time_t)(ms / 1000);
        limit.tv_nsec = (long)(ms - (lua_Number)limit.tv_sec * 1000) * 1000000L;
        wait = &limit;
    }
    int n;
    while ((n = kevent(p->fd, NULL, 0, events, MAX_EVENTS, wait)) < 0 && errno == EINTR) {
        /* A signal: let the caller look at the clock and the queues. */
        n = 0;
        break;
    }
    if (n < 0)
        return luna_std_fail_errno(L, "async", "kevent", errno);
    /* One entry per descriptor: its read and write events come apart in kqueue and are joined here. */
    int count = 0;
    int fds[MAX_EVENTS];
    int flags[MAX_EVENTS]; /* 1 read, 2 write */
    for (int i = 0; i < n; ++i) {
        int fd = (int)events[i].ident;
        int bits = 0;
        if (events[i].flags & (EV_ERROR | EV_EOF))
            bits = 3;
        else if (events[i].filter == EVFILT_READ)
            bits = 1;
        else if (events[i].filter == EVFILT_WRITE)
            bits = 2;
        int at = 0;
        while (at < count && fds[at] != fd)
            ++at;
        if (at == count) {
            fds[count] = fd;
            flags[count] = 0;
            ++count;
        }
        flags[at] |= bits;
    }
    lua_createtable(L, count, 0);
    lua_createtable(L, count, 0);
    for (int i = 0; i < count; ++i) {
        lua_pushinteger(L, fds[i]);
        lua_rawseti(L, -3, i + 1);
        lua_pushstring(L, flags[i] == 3 ? "rw" : flags[i] == 1 ? "r" : "w");
        lua_rawseti(L, -2, i + 1);
    }
    return 2;
}
