/*
 *  _____________________________________
 * / luna/src/std/async/poll_linux.c     \
 * |                                     |
 * | @std.async's poller on Linux: epoll |
 * |                                     |
 * | License: MPL 2.0                    |
 * |                                     |
 * \ Copyright (c) 2026 wux4an           /
 *  -------------------------------------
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
#include <stdint.h>
#include <string.h>
#include <sys/epoll.h>
#include <unistd.h>

/* The event loop's poller on Linux: epoll, level-triggered. The scheduler keeps, per descriptor, what it waits for
 * (read, write or both). */

#define MAX_EVENTS 256

typedef struct {
    int fd;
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
    p->fd = epoll_create1(EPOLL_CLOEXEC);
    if (p->fd < 0)
        return luna_std_fail_errno(L, "async.poller", "epoll_create1", errno);
    luaL_getmetatable(L, LUNA_ASYNC_POLLER);
    lua_setmetatable(L, -2);
    return 1;
}

int luna_async_poller_close(lua_State *L) {
    Poller *p = luaL_checkudata(L, 1, LUNA_ASYNC_POLLER);
    if (p->fd >= 0)
        close(p->fd);
    p->fd = -1;
    return 0;
}

/* poller:set(fd, read, write) -> true | nil, message, code. Both false:
 * the descriptor is no longer watched. `known` (4th argument) says whether
 * it is watched already (modify instead of add). */
int luna_async_poller_set(lua_State *L) {
    Poller *p = check_poller(L);
    int fd = (int)luaL_checkinteger(L, 2);
    int read = lua_toboolean(L, 3), write = lua_toboolean(L, 4);
    int known = lua_toboolean(L, 5);
    struct epoll_event event;
    memset(&event, 0, sizeof event);
    event.data.fd = fd;
    event.events = (read ? EPOLLIN | EPOLLRDHUP : 0) | (write ? EPOLLOUT : 0);
    int op = !read && !write ? EPOLL_CTL_DEL : known ? EPOLL_CTL_MOD : EPOLL_CTL_ADD;
    if (epoll_ctl(p->fd, op, fd, &event) != 0) {
        /* A descriptor already closed is no longer watched by the kernel. */
        if (op == EPOLL_CTL_DEL && (errno == EBADF || errno == ENOENT)) {
            lua_pushboolean(L, 1);
            return 1;
        }
        return luna_std_fail_errno(L, "async", "epoll_ctl", errno);
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* poller:wait(timeout) -> {fd, ...}, {"r" | "w" | "rw", ...}. timeout in
 * seconds, negative: until an event. A hang-up or an error counts as both
 * readable and writable: the next read or write reports it. */
int luna_async_poller_wait(lua_State *L) {
    Poller *p = check_poller(L);
    lua_Number timeout = luaL_checknumber(L, 2);
    int ms = timeout < 0 ? -1 : (int)(timeout * 1000 + 0.999);
    struct epoll_event events[MAX_EVENTS];
    int n;
    while ((n = epoll_wait(p->fd, events, MAX_EVENTS, ms)) < 0 && errno == EINTR) {
        /* A signal: let the caller look at the clock and the queues. */
        n = 0;
        break;
    }
    if (n < 0)
        return luna_std_fail_errno(L, "async", "epoll_wait", errno);
    lua_createtable(L, n, 0);
    lua_createtable(L, n, 0);
    for (int i = 0; i < n; ++i) {
        uint32_t e = events[i].events;
        int broken = (e & (EPOLLERR | EPOLLHUP)) != 0;
        int read = broken || (e & (EPOLLIN | EPOLLRDHUP)) != 0;
        int write = broken || (e & EPOLLOUT) != 0;
        lua_pushinteger(L, events[i].data.fd);
        lua_rawseti(L, -3, i + 1);
        lua_pushstring(L, read && write ? "rw" : read ? "r" : "w");
        lua_rawseti(L, -2, i + 1);
    }
    return 2;
}
