/*
 *  ___________________________________
 * / luna/src/std/async/poll_windows.c \
 * |                                   |
 * | @std.async's poller on windows    |
 * |                                   |
 * | License: MPL 2.0                  |
 * |                                   |
 * \ Copyright (c) 2026 wux4an         /
 *  -----------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#define WIN32_LEAN_AND_MEAN
#include <winsock2.h> /* (before windows.h: the poller asks sockets with WSAPoll) */

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"
#include "poll.h"

#include "lauxlib.h"
#include "lua.h"

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define MAX_EVENTS 256

/* Windows' poller (internals/specs/release-pipeline.md, phase 5b, stage 2). What it watches are handles, which the
 * module calls descriptors: the process handles, events (wakers, threads) and the console's input are waitable, so
 * one WaitForMultipleObjects covers them; a pipe is not (its handle is signaled by nothing), so each pipe is looked
 * at with PeekNamedPipe on a short tick while any is watched; a file is always ready; a socket (a handle that answers
 * getsockopt) is asked with WSAPoll on the same tick. */
typedef struct {
    int fd;
    HANDLE handle;
    unsigned char want; /* 1 read, 2 write */
    unsigned char kind; /* KIND_* */
} Watch;

/* The handle a descriptor stands for: 0, 1 and 2 are the standard streams (a C runtime's descriptor, which programs
 * hand to the poller: luna lsp reads fd 0); anything else is already a handle. */
static HANDLE handle_of_fd(int fd) {
    if (fd == 0)
        return GetStdHandle(STD_INPUT_HANDLE);
    if (fd == 1)
        return GetStdHandle(STD_OUTPUT_HANDLE);
    if (fd == 2)
        return GetStdHandle(STD_ERROR_HANDLE);
    return (HANDLE)(intptr_t)fd;
}
enum { KIND_WAIT, KIND_PIPE, KIND_READY, KIND_SOCKET };
#define MAX_WAIT 63
#define PIPE_TICK_MS 2

typedef struct {
    int fd;
    Watch *items;
    int count, capacity;
    int closed;
} Poller;

static Poller *check_poller(lua_State *L) {
    Poller *p = luaL_checkudata(L, 1, LUNA_ASYNC_POLLER);
    if (p->closed)
        luaL_error(L, "async: the poller is closed");
    return p;
}

/* poller() -> a poller */
int luna_async_poller_new(lua_State *L) {
    Poller *p = lua_newuserdata(L, sizeof *p);
    memset(p, 0, sizeof *p);
    p->fd = 0;
    luaL_getmetatable(L, LUNA_ASYNC_POLLER);
    lua_setmetatable(L, -2);
    return 1;
}

int luna_async_poller_close(lua_State *L) {
    Poller *p = luaL_checkudata(L, 1, LUNA_ASYNC_POLLER);
    free(p->items);
    p->items = NULL;
    p->count = p->capacity = 0;
    p->closed = 1;
    p->fd = -1;
    return 0;
}

/* poller:set(fd, read, write) -> true | nil, message, code. Both false:
 * the descriptor is no longer watched. */
int luna_async_poller_set(lua_State *L) {
    Poller *p = check_poller(L);
    int fd = (int)luaL_checkinteger(L, 2);
    int read = lua_toboolean(L, 3), write = lua_toboolean(L, 4);
    int at = 0;
    while (at < p->count && p->items[at].fd != fd)
        ++at;
    if (!read && !write) {
        if (at < p->count)
            p->items[at] = p->items[--p->count];
        lua_pushboolean(L, 1);
        return 1;
    }
    if (at == p->count) {
        if (p->count == p->capacity) {
            int capacity = p->capacity ? p->capacity * 2 : 16;
            Watch *grown = realloc(p->items, sizeof(Watch) * (size_t)capacity);
            if (!grown)
                return luaL_error(L, "async: out of memory");
            p->items = grown;
            p->capacity = capacity;
        }
        HANDLE handle = handle_of_fd(fd);
        p->items[at].handle = handle;
        DWORD type = GetFileType(handle);
        unsigned char kind = KIND_WAIT;
        int socket_type = 0, socket_len = sizeof socket_type;
        if (fd > 2 && getsockopt((SOCKET)(intptr_t)handle, SOL_SOCKET, SO_TYPE, (char *)&socket_type, &socket_len) == 0)
            kind = KIND_SOCKET;
        else if (type == FILE_TYPE_PIPE)
            kind = KIND_PIPE;
        else if (type == FILE_TYPE_DISK)
            kind = KIND_READY;
        else if (type == FILE_TYPE_CHAR) {
            DWORD mode;
            kind = GetConsoleMode(handle, &mode) ? KIND_WAIT : KIND_READY;
        }
        p->items[at].fd = fd;
        p->items[at].kind = kind;
        ++p->count;
    }
    p->items[at].want = (unsigned char)((read ? 1 : 0) | (write ? 2 : 0));
    lua_pushboolean(L, 1);
    return 1;
}

/* poller:wait(timeout) -> {fd, ...}, {"r" | "w" | "rw", ...}. timeout in
 * seconds, negative: until an event. A hang-up or an error counts as both
 * readable and writable: the next read or write reports it. */
int luna_async_poller_wait(lua_State *L) {
    Poller *p = check_poller(L);
    lua_Number timeout = luaL_checknumber(L, 2);
    int fds[MAX_EVENTS];
    int flags[MAX_EVENTS]; /* 1 read, 2 write */
    int count = 0;
    LARGE_INTEGER frequency, start;
    QueryPerformanceFrequency(&frequency);
    QueryPerformanceCounter(&start);
    for (;;) {
        count = 0;
        HANDLE waiting[MAX_WAIT];
        int waiting_at[MAX_WAIT];
        int nwaiting = 0, npipes = 0;
        for (int i = 0; i < p->count && count < MAX_EVENTS; ++i) {
            Watch *w = &p->items[i];
            HANDLE h = w->handle;
            int bits = (w->want & 2) ? 2 : 0;
            if (w->kind == KIND_SOCKET && (w->want & 2)) {
                /* (a connect in progress is writable once it ends, well or not; a bound or accepted one at once) */
                WSAPOLLFD item = {(SOCKET)(intptr_t)h, POLLWRNORM, 0};
                ++npipes;
                bits = WSAPoll(&item, 1, 0) > 0 && item.revents != 0 ? 2 : 0;
                if (bits && (item.revents & (POLLERR | POLLHUP | POLLNVAL)))
                    bits = 3;
            }
            if (w->want & 1) {
                if (w->kind == KIND_READY) {
                    bits |= 1;
                } else if (w->kind == KIND_SOCKET) {
                    WSAPOLLFD item = {(SOCKET)(intptr_t)h, POLLRDNORM, 0};
                    ++npipes; /* (looked at on the tick, as a pipe is) */
                    if (WSAPoll(&item, 1, 0) > 0 && item.revents != 0)
                        bits |= (item.revents & (POLLERR | POLLHUP | POLLNVAL)) ? 3 : 1;
                } else if (w->kind == KIND_PIPE) {
                    DWORD available = 0;
                    ++npipes;
                    /* (a broken pipe is readable: the read reports the end) */
                    if (!PeekNamedPipe(h, NULL, 0, NULL, &available, NULL))
                        bits |= 3;
                    else if (available > 0)
                        bits |= 1;
                } else if (nwaiting < MAX_WAIT) {
                    waiting[nwaiting] = h;
                    waiting_at[nwaiting++] = i;
                } else if (WaitForSingleObject(h, 0) == WAIT_OBJECT_0) {
                    bits |= 1;
                }
            }
            if (bits) {
                fds[count] = w->fd;
                flags[count++] = bits;
            }
        }
        /* The waitable ones: whichever is signaled now, or the first to be within the slice. */
        LARGE_INTEGER now;
        QueryPerformanceCounter(&now);
        double elapsed = (double)(now.QuadPart - start.QuadPart) / (double)frequency.QuadPart;
        double left = timeout < 0 ? -1 : timeout - elapsed;
        int expired = timeout >= 0 && left <= 0;
        DWORD slice;
        if (count > 0 || expired)
            slice = 0;
        else if (npipes > 0)
            slice = (timeout >= 0 && left * 1000 < PIPE_TICK_MS) ? (DWORD)(left * 1000 + 0.999) : PIPE_TICK_MS;
        else
            slice = timeout < 0 ? INFINITE : (DWORD)(left * 1000 + 0.999);
        if (nwaiting > 0) {
            DWORD got = WaitForMultipleObjects((DWORD)nwaiting, waiting, FALSE, slice);
            if (got < WAIT_OBJECT_0 + (DWORD)nwaiting) {
                /* the first to be signaled, and any other that is as well */
                for (int k = 0; k < nwaiting && count < MAX_EVENTS; ++k) {
                    if (k == (int)(got - WAIT_OBJECT_0) || WaitForSingleObject(waiting[k], 0) == WAIT_OBJECT_0) {
                        fds[count] = p->items[waiting_at[k]].fd;
                        flags[count++] = 1;
                    }
                }
            }
        } else if (slice > 0) {
            Sleep(slice);
        }
        if (count > 0 || expired)
            break;
        /* nothing yet: look again (a pipe may have data now, the timeout may be over) */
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
