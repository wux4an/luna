/*
 *  _______________________________________
 * / luna/src/std/async/native.c           \
 * |                                       |
 * | @std.async core: the epoll poller,    |
 * | the monotonic clock, the signal waker |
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
#include "std/os.h"
#include "std/std.h"
#include "thread.h"

#include "lauxlib.h"
#include "lstate.h"
#include "lua.h"

#include <errno.h>
#include <string.h>
#include <stdint.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>
#if defined(__linux__)
#include <sys/epoll.h>
#else
#include <sys/event.h>
#include <sys/time.h>
#include <sys/types.h>
#endif

#define POLLER "std.async.poller"
#define MAX_EVENTS 256

/* The event loop's poller, level-triggered: epoll on Linux, kqueue elsewhere (macOS, the BSDs). The scheduler keeps,
 * per descriptor, what it waits for (read, write or both). */
typedef struct {
    int fd;
#if !defined(__linux__)
    /* kqueue has a filter per kind of event: what is registered for each descriptor (1 read, 2 write). */
    unsigned char *registered;
    int capacity;
#endif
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
    memset(p, 0, sizeof *p);
#if defined(__linux__)
    p->fd = epoll_create1(EPOLL_CLOEXEC);
    if (p->fd < 0)
        return luna_std_fail_errno(L, "async.poller", "epoll_create1", errno);
#else
    p->fd = kqueue();
    if (p->fd < 0)
        return luna_std_fail_errno(L, "async.poller", "kqueue", errno);
    fcntl(p->fd, F_SETFD, FD_CLOEXEC);
#endif
    luaL_getmetatable(L, POLLER);
    lua_setmetatable(L, -2);
    return 1;
}

static int poller_gc(lua_State *L) {
    Poller *p = luaL_checkudata(L, 1, POLLER);
    if (p->fd >= 0)
        close(p->fd);
    p->fd = -1;
#if !defined(__linux__)
    free(p->registered);
    p->registered = NULL;
    p->capacity = 0;
#endif
    return 0;
}

/* poller:set(fd, read, write) -> true | nil, message, code. Both false:
 * the descriptor is no longer watched. `known` (4th argument) says whether
 * it is watched already (modify instead of add). */
static int poller_set(lua_State *L) {
    Poller *p = check_poller(L);
    int fd = (int)luaL_checkinteger(L, 2);
    int read = lua_toboolean(L, 3), write = lua_toboolean(L, 4);
#if defined(__linux__)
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
#else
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
#endif
}

/* poller:wait(timeout) -> {fd, ...}, {"r" | "w" | "rw", ...}. timeout in
 * seconds, negative: until an event. A hang-up or an error counts as both
 * readable and writable: the next read or write reports it. */
static int poller_wait(lua_State *L) {
    Poller *p = check_poller(L);
    lua_Number timeout = luaL_checknumber(L, 2);
#if defined(__linux__)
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
#else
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
#endif
}

/* now() -> seconds of the monotonic clock */
static int c_now(lua_State *L) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    lua_pushnumber(L, (lua_Number)ts.tv_sec + (lua_Number)ts.tv_nsec / 1e9);
    return 1;
}

/* A waker's two ends: the poller watches the read end (what `waker()` returns), and `wake` writes the other (the
 * same descriptor on Linux, where it is an eventfd). */
#define MAX_WAKERS 32
static struct {
    int rfd;
    int wfd;
} wakers[MAX_WAKERS];
static int nwakers;

/* waker() -> an eventfd (a pipe's read end elsewhere) | nil, message, code: signal handlers write to it
 * (wake) so the poller returns and the loop delivers the signal; the loop
 * empties it (drain). */
static int c_waker(lua_State *L) {
    if (nwakers >= MAX_WAKERS)
        return luna_std_fail(L, "async", "busy", "too many wakers (%d)", MAX_WAKERS);
    luna_notifier n;
    if (luna_notifier_open(&n) != 0)
        return luna_std_fail_errno(L, "async", "eventfd", errno);
    wakers[nwakers].rfd = n.rfd;
    wakers[nwakers].wfd = n.wfd;
    ++nwakers;
    lua_pushinteger(L, n.rfd);
    return 1;
}

/* wake(fd) */
static int c_wake(lua_State *L) {
    int rfd = (int)luaL_checkinteger(L, 1);
    for (int i = 0; i < nwakers; ++i) {
        if (wakers[i].rfd == rfd) {
            luna_notifier_post(wakers[i].wfd);
            return 0;
        }
    }
    return 0;
}

/* drain(fd) */
static int c_drain(lua_State *L) {
    luna_notifier_drain((int)luaL_checkinteger(L, 1));
    return 0;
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
        {"waker", c_waker},
        {"wake", c_wake},
        {"drain", c_drain},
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
    luna_std_async_thread_register(L);
    return 1;
}
