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

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#endif

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"
#include "poll.h"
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

/* now() -> seconds of the monotonic clock */
static int c_now(lua_State *L) {
#if defined(_WIN32)
    LARGE_INTEGER frequency, now;
    QueryPerformanceFrequency(&frequency);
    QueryPerformanceCounter(&now);
    lua_pushnumber(L, (lua_Number)now.QuadPart / (lua_Number)frequency.QuadPart);
    return 1;
#endif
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
        {"set", luna_async_poller_set},
        {"wait", luna_async_poller_wait},
        {"close", luna_async_poller_close},
        {NULL, NULL},
    };
    static const luaL_Reg functions[] = {
        {"poller", luna_async_poller_new},
        {"now", c_now},
        {"yieldable", c_yieldable},
        {"waker", c_waker},
        {"wake", c_wake},
        {"drain", c_drain},
        {NULL, NULL},
    };
    luaL_newmetatable(L, LUNA_ASYNC_POLLER);
    lua_pushcfunction(L, luna_async_poller_close);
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

