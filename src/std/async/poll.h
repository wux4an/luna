/*
 *  ____________________________________
 * / luna/src/std/async/poll.h          \
 * |                                    |
 * | @std.async's poller: the interface |
 * |                                    |
 * | License: MPL 2.0                   |
 * |                                    |
 * \ Copyright (c) 2026 wux4an          /
 *  ------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_ASYNC_POLL_H
#define LUNA_STD_ASYNC_POLL_H

#include "lua.h"

/* The event loop's poller, one implementation per system (poll_linux.c: epoll, poll_darwin.c: kqueue,
 * poll_windows.c: handles and WSAPoll; internals/specs/native-per-os.md). native.c registers these as the
 * `poller` function and the methods of the poller's metatable. The scheduler keeps, per descriptor, what it waits
 * for (read, write or both). */

#define LUNA_ASYNC_POLLER "std.async.poller"

/* poller() -> a poller | nil, message, code */
int luna_async_poller_new(lua_State *L);
/* poller:set(fd, read, write, known) -> true | nil, message, code */
int luna_async_poller_set(lua_State *L);
/* poller:wait(timeout) -> {fd, ...}, {"r" | "w" | "rw", ...} */
int luna_async_poller_wait(lua_State *L);
/* poller:close(), also the __gc */
int luna_async_poller_close(lua_State *L);

#endif
