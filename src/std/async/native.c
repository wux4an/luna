/*
 *  _______________________________________
 * / luna/src/std/async/native.c           \
 * |                                       |
 * | @std.async core: the epoll poller and |
 * | the monotonic clock                   |
 * |                                       |
 * | License: MPL 2.0                      |
 * |                                       |
 * \ Copyright (c) 2026 wux4an             /
 *  ---------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lstate.h"
#include "lua.h"

#include <errno.h>
#include <string.h>
#include <sys/epoll.h>
#include <time.h>
#include <unistd.h>

#define POLLER "std.async.poller"
#define MAX_EVENTS 256

/* The event loop's poller: epoll, level-triggered. The scheduler keeps,
 * per descriptor, what it waits for (read, write or both). */
typedef struct {
    int fd;
} Poller;

static Poller *check_poller(lua_State *L) {
    Poller *p = luaL_checkudata(L, 1, POLLER);
    if (p->fd < 0)
        luaL_error(L, "async: the poller is closed");
    return p;
}

/* poller() -> a poller */
static int c_poller(lua_State *L) {
    Poller *p = lua_newuserdata(L, sizeof *p);
    p->fd = epoll_create1(EPOLL_CLOEXEC);
    if (p->fd < 0)
        return luna_std_fail_errno(L, "async.poller", "epoll_create1", errno);
    luaL_getmetatable(L, POLLER);
    lua_setmetatable(L, -2);
    return 1;
}

static int poller_gc(lua_State *L) {
    Poller *p = luaL_checkudata(L, 1, POLLER);
    if (p->fd >= 0)
        close(p->fd);
    p->fd = -1;
    return 0;
}

/* poller:set(fd, read, write) -> true | nil, message, code. Both false:
 * the descriptor is no longer watched. `known` (4th argument) says whether
 * it is watched already (modify instead of add). */
static int poller_set(lua_State *L) {
    Poller *p = check_poller(L);
    int fd = (int)luaL_checkinteger(L, 2);
    int read = lua_toboolean(L, 3), write = lua_toboolean(L, 4), known = lua_toboolean(L, 5);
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
static int poller_wait(lua_State *L) {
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

/* now() -> seconds of the monotonic clock */
static int c_now(lua_State *L) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    lua_pushnumber(L, (lua_Number)ts.tv_sec + (lua_Number)ts.tv_nsec / 1e9);
    return 1;
}

/* yieldable() -> whether the running coroutine can yield here. Lua 5.1
 * calls a generic for's iterator and metamethods through luaD_call, which
 * counts a C call: a yield there fails with a message that does not say
 * why, so the scheduler asks first. */
static int c_yieldable(lua_State *L) {
    lua_pushboolean(L, L->nCcalls <= L->baseCcalls);
    return 1;
}

int luaopen_std_async_native(lua_State *L) {
    static const luaL_Reg poller_methods[] = {
        {"set", poller_set},
        {"wait", poller_wait},
        {"close", poller_gc},
        {NULL, NULL},
    };
    static const luaL_Reg functions[] = {
        {"poller", c_poller},
        {"now", c_now},
        {"yieldable", c_yieldable},
        {NULL, NULL},
    };
    luaL_newmetatable(L, POLLER);
    lua_pushcfunction(L, poller_gc);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, poller_methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);

    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
