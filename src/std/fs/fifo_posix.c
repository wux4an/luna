/*
 *  ___________________________________
 * / luna/src/std/fs/fifo_posix.c      \
 * |                                   |
 * | @std.fs FIFOs on Linux and macOS: |
 * | mkfifo                            |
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

#define _GNU_SOURCE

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

/* A FIFO path is a file the system makes (mkfifo(2)); the Windows twin is fifo_windows.c. */

/* A mode argument: an integer, or -1 when absent (nil). */
static int opt_mode(lua_State *L, int index) {
    return lua_isnoneornil(L, index) ? -1 : (int)luaL_checkinteger(L, index);
}

/* --- Named pipes -------------------------------------------------------------------- */

/* A FIFO opened for reading and writing without blocking: Linux never blocks the open of
 * a FIFO read-write, the reader never sees the end of the file, and a read or a write that
 * would wait answers at once. @std.async waits on its descriptor. */
#define FIFO_TYPE "std.fs.fifo"

typedef struct {
    int fd; /* -1 once closed */
    char *path;
} Fifo;

static Fifo *check_fifo(lua_State *L) {
    Fifo *fifo = (Fifo *)luaL_checkudata(L, 1, FIFO_TYPE);
    if (fifo->fd < 0)
        luaL_error(L, "attempt to use a closed fifo (%s)", fifo->path);
    return fifo;
}

/* mkfifo(path, mode, func) -> true | nil, message, code */
static int core_mkfifo(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    int mode = opt_mode(L, 2);
    const char *func = luaL_checkstring(L, 3);
    if (mkfifo(path, (mode_t)(mode < 0 ? 0600 : mode)) != 0)
        return luna_std_fail_errno(L, func, path, errno);
    if (mode >= 0 && chmod(path, (mode_t)mode) != 0)
        return luna_std_fail_errno(L, func, path, errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* fifo_open(path, func) -> fifo | nil, message, code */
static int core_fifo_open(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    int fd = open(path, O_RDWR | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0)
        return luna_std_fail_errno(L, func, path, errno);
    struct stat info;
    if (fstat(fd, &info) != 0) {
        int err = errno;
        close(fd);
        return luna_std_fail_errno(L, func, path, err);
    }
    if (!S_ISFIFO(info.st_mode)) {
        close(fd);
        return luna_std_fail(L, func, "invalid", "%s: not a named pipe", path);
    }
    Fifo *fifo = (Fifo *)lua_newuserdata(L, sizeof(Fifo));
    fifo->fd = fd;
    fifo->path = strdup(path);
    if (!fifo->path) {
        close(fd);
        return luaL_error(L, "out of memory");
    }
    luaL_getmetatable(L, FIFO_TYPE);
    lua_setmetatable(L, -2);
    return 1;
}

/* fifo:read(n) -> up to n bytes, "" when nothing is there now | nil, message, code */
static int fifo_read(lua_State *L) {
    Fifo *fifo = check_fifo(L);
    lua_Integer n = luaL_checkinteger(L, 2);
    luaL_argcheck(L, n > 0, 2, "must be greater than 0");
    if (n > 1 << 20)
        n = 1 << 20;
    char *buffer = (char *)malloc((size_t)n);
    if (!buffer)
        return luaL_error(L, "out of memory");
    ssize_t got;
    do {
        got = read(fifo->fd, buffer, (size_t)n);
    } while (got < 0 && errno == EINTR);
    if (got < 0) {
        int err = errno;
        free(buffer);
        if (err == EAGAIN || err == EWOULDBLOCK) {
            lua_pushliteral(L, "");
            return 1;
        }
        return luna_std_fail_errno(L, "fifo:read", fifo->path, err);
    }
    lua_pushlstring(L, buffer, (size_t)got);
    free(buffer);
    return 1;
}

/* fifo:write(data) -> bytes written (0 when the pipe is full) | nil, message, code */
static int fifo_write(lua_State *L) {
    Fifo *fifo = check_fifo(L);
    size_t size;
    const char *data = luaL_checklstring(L, 2, &size);
    if (size == 0) {
        lua_pushinteger(L, 0);
        return 1;
    }
    ssize_t put;
    do {
        put = write(fifo->fd, data, size);
    } while (put < 0 && errno == EINTR);
    if (put < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK) {
            lua_pushinteger(L, 0);
            return 1;
        }
        return luna_std_fail_errno(L, "fifo:write", fifo->path, errno);
    }
    lua_pushinteger(L, (lua_Integer)put);
    return 1;
}

static int fifo_fd(lua_State *L) {
    lua_pushinteger(L, check_fifo(L)->fd);
    return 1;
}

/* fifo:gone() -> false: only Windows' pipes know that the other end broke (win32pipe.c); here the bridge names
 * its clients' processes instead. */
static int fifo_gone(lua_State *L) {
    (void)check_fifo(L);
    lua_pushboolean(L, 0);
    return 1;
}

static int fifo_close(lua_State *L) {
    Fifo *fifo = (Fifo *)luaL_checkudata(L, 1, FIFO_TYPE);
    if (fifo->fd >= 0) {
        close(fifo->fd);
        fifo->fd = -1;
    }
    lua_pushboolean(L, 1);
    return 1;
}

static int fifo_gc(lua_State *L) {
    Fifo *fifo = (Fifo *)luaL_checkudata(L, 1, FIFO_TYPE);
    if (fifo->fd >= 0)
        close(fifo->fd);
    fifo->fd = -1;
    free(fifo->path);
    fifo->path = NULL;
    return 0;
}

static void register_fifo_type(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"close", fifo_close}, {"fd", fifo_fd}, {"gone", fifo_gone}, {"read", fifo_read}, {"write", fifo_write},
        {NULL, NULL},
    };
    luaL_newmetatable(L, FIFO_TYPE);
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, fifo_gc);
    lua_setfield(L, -2, "__gc");
    lua_pop(L, 1);
}

/* Registers the FIFO type and the module's mkfifo and fifo_open on the table on top of the stack. */
void luna_fs_fifo_register(lua_State *L) {
    register_fifo_type(L);
    lua_pushcfunction(L, core_mkfifo);
    lua_setfield(L, -2, "mkfifo");
    lua_pushcfunction(L, core_fifo_open);
    lua_setfield(L, -2, "fifo_open");
}

/* (Only Windows keeps a registry of named pipes to let go of.) */
int luna_fs_fifo_unpin(const char *path) {
    (void)path;
    return 0;
}
