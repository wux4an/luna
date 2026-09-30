/*
 *  _____________________________________
 * / luna/src/std/fs/native.c            \
 * |                                     |
 * | @std.fs: native core (system calls) |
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

#define _GNU_SOURCE /* mkostemp */

#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

/* The native core of @std.fs (docs/specs/std-fs.md): system calls that
 * return the error convention (docs/specs/std-conventions.md). The public
 * API, its options and their checks are in fs.lua. Every function takes
 * the public name (`func`, "fs.write") to prefix its messages. */

/* A mode argument: an integer, or -1 when absent (nil). */
static int opt_mode(lua_State *L, int index) {
    return lua_isnoneornil(L, index) ? -1 : (int)luaL_checkinteger(L, index);
}

static mode_t current_umask(void) {
    mode_t mask = umask(0);
    umask(mask);
    return mask;
}

static int write_all(int fd, const char *data, size_t size) {
    while (size > 0) {
        ssize_t n = write(fd, data, size);
        if (n < 0) {
            if (errno == EINTR)
                continue;
            return errno;
        }
        data += n;
        size -= (size_t)n;
    }
    return 0;
}

/* mkdir, and with `parents` every missing ancestor too (an existing
 * directory is then fine). An explicit mode (>= 0) is applied exactly to
 * the directories created; otherwise 0777 minus the umask. Returns 0, or
 * an errno with `failed` set to the path that failed (malloc'd). */
static int make_dir(const char *path, int mode, int parents, char **failed) {
    *failed = NULL;
    if (!parents) {
        if (mkdir(path, mode >= 0 ? (mode_t)mode : 0777) != 0)
            return errno;
        if (mode >= 0 && chmod(path, (mode_t)mode) != 0)
            return errno;
        return 0;
    }
    size_t size = strlen(path);
    char *copy = malloc(size + 1);
    if (!copy)
        return ENOMEM;
    memcpy(copy, path, size + 1);
    int result = 0;
    for (char *p = copy + 1;; ++p) {
        if (*p != '/' && *p != '\0')
            continue;
        char saved = *p;
        *p = '\0';
        if (p > copy && p[-1] != '/') {
            if (mkdir(copy, mode >= 0 ? (mode_t)mode : 0777) == 0) {
                if (mode >= 0 && chmod(copy, (mode_t)mode) != 0) {
                    result = errno;
                    break;
                }
            } else {
                int err = errno;
                struct stat info;
                if (err != EEXIST) {
                    result = err;
                    break;
                }
                if (stat(copy, &info) != 0) {
                    result = errno;
                    break;
                }
                if (!S_ISDIR(info.st_mode)) {
                    result = ENOTDIR;
                    break;
                }
            }
        }
        *p = saved;
        if (saved == '\0')
            break;
    }
    if (result)
        *failed = copy;
    else
        free(copy);
    return result;
}

/* The directory part of `path` (malloc'd), or NULL when it has none. */
static char *dir_of(const char *path) {
    const char *slash = strrchr(path, '/');
    if (!slash)
        return NULL;
    size_t size = slash == path ? 1 : (size_t)(slash - path);
    char *dir = malloc(size + 1);
    if (dir) {
        memcpy(dir, path, size);
        dir[size] = '\0';
    }
    return dir;
}

/* read(path, func) -> string | nil, message, code */
static int core_read(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0)
        return luna_std_fail_errno(L, func, path, errno);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (;;) {
        char *chunk = luaL_prepbuffer(&b);
        ssize_t n = read(fd, chunk, LUAL_BUFFERSIZE);
        if (n < 0) {
            if (errno == EINTR)
                continue;
            int err = errno;
            close(fd);
            return luna_std_fail_errno(L, func, path, err);
        }
        if (n == 0)
            break;
        luaL_addsize(&b, (size_t)n);
    }
    close(fd);
    luaL_pushresult(&b);
    return 1;
}

/* Writes into a temporary file next to `path`, flushes it to disk and
 * renames it over `path`. Returns 0 or an errno. */
static int write_atomic(const char *path, const char *data, size_t size, int mode) {
    const char *slash = strrchr(path, '/');
    const char *base = slash ? slash + 1 : path;
    size_t dir_len = slash ? (size_t)(slash - path) + 1 : 0;
    size_t len = dir_len + 1 + strlen(base) + sizeof(".tmp-XXXXXX");
    char *temp = malloc(len);
    if (!temp)
        return ENOMEM;
    memcpy(temp, path, dir_len);
    strcpy(temp + dir_len, ".");
    strcat(temp + dir_len, base);
    strcat(temp + dir_len, ".tmp-XXXXXX");

    /* An existing file keeps its mode; a new one gets `mode`, else 0666
     * minus the umask. */
    struct stat info;
    mode_t final_mode;
    if (stat(path, &info) == 0 && S_ISREG(info.st_mode))
        final_mode = info.st_mode & 07777;
    else
        final_mode = mode >= 0 ? (mode_t)mode : (0666 & ~current_umask());

    int fd = mkostemp(temp, O_CLOEXEC);
    if (fd < 0) {
        int err = errno;
        free(temp);
        return err;
    }
    int err = 0;
    if (fchmod(fd, final_mode) != 0)
        err = errno;
    if (!err)
        err = write_all(fd, data, size);
    if (!err && fsync(fd) != 0)
        err = errno;
    if (close(fd) != 0 && !err)
        err = errno;
    if (!err && rename(temp, path) != 0)
        err = errno;
    if (err) {
        unlink(temp);
        free(temp);
        return err;
    }
    free(temp);
    /* The rename itself reaches the disk with the directory (best effort). */
    char *dir = dir_of(path);
    int dir_fd = open(dir ? dir : ".", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    free(dir);
    if (dir_fd >= 0) {
        fsync(dir_fd);
        close(dir_fd);
    }
    return 0;
}

/* Opens `path` for writing, creating it with `mode` (exactly, when >= 0)
 * if missing. Returns a descriptor, or -1 with errno set. */
static int open_for_write(const char *path, int append, int mode) {
    int flags = O_WRONLY | O_CLOEXEC | (append ? O_APPEND : O_TRUNC);
    for (;;) {
        int fd = open(path, flags | O_CREAT | O_EXCL, mode >= 0 ? (mode_t)mode : 0666);
        if (fd >= 0) {
            if (mode >= 0 && fchmod(fd, (mode_t)mode) != 0) {
                int err = errno;
                close(fd);
                errno = err;
                return -1;
            }
            return fd;
        }
        if (errno != EEXIST)
            return -1;
        fd = open(path, flags);
        if (fd >= 0 || errno != ENOENT)
            return fd;
        /* Removed in between: try to create it again. */
    }
}

/* write(path, data, append, mode, atomic, parents, func) -> true | nil, message, code */
static int core_write(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    size_t size;
    const char *data = luaL_checklstring(L, 2, &size);
    int append = lua_toboolean(L, 3);
    int mode = opt_mode(L, 4);
    int atomic = lua_toboolean(L, 5);
    int parents = lua_toboolean(L, 6);
    const char *func = luaL_checkstring(L, 7);

    if (parents) {
        char *dir = dir_of(path);
        if (dir) {
            char *failed;
            int err = make_dir(dir, -1, 1, &failed);
            free(dir);
            if (err) {
                lua_pushstring(L, failed);
                free(failed);
                return luna_std_fail_errno(L, func, lua_tostring(L, -1), err);
            }
        }
    }
    if (atomic) {
        int err = write_atomic(path, data, size, mode);
        if (err)
            return luna_std_fail_errno(L, func, path, err);
        lua_pushboolean(L, 1);
        return 1;
    }
    int fd = open_for_write(path, append, mode);
    if (fd < 0)
        return luna_std_fail_errno(L, func, path, errno);
    int err = write_all(fd, data, size);
    if (close(fd) != 0 && !err)
        err = errno;
    if (err)
        return luna_std_fail_errno(L, func, path, err);
    lua_pushboolean(L, 1);
    return 1;
}

/* mkdir(path, mode, parents, func) -> true | nil, message, code */
static int core_mkdir(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    int mode = opt_mode(L, 2);
    int parents = lua_toboolean(L, 3);
    const char *func = luaL_checkstring(L, 4);
    char *failed;
    int err = make_dir(path, mode, parents, &failed);
    if (err) {
        lua_pushstring(L, failed ? failed : path);
        free(failed);
        return luna_std_fail_errno(L, func, lua_tostring(L, -1), err);
    }
    lua_pushboolean(L, 1);
    return 1;
}

int luaopen_std_fs_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"mkdir", core_mkdir},
        {"read", core_read},
        {"write", core_write},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
