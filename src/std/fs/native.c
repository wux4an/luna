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
#include "std/glob.h"
#include "std/os.h"
#include "std/winposix.h"
#include "std/std.h"

#include "lauxlib.h"

#ifndef _WIN32
#include <dirent.h>
#endif
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <math.h>
#ifndef _WIN32
#include <poll.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef __linux__
#include <sys/inotify.h>
#endif
#include <stdint.h>
#include <sys/stat.h>
#include <sys/types.h>
#ifdef __APPLE__
#include <sys/sysctl.h>
#endif
#include <time.h>
#include <unistd.h>
#include "std/winfs.h" /* last: on Windows it takes over open, stat, mkdir... (UTF-8 names, POSIX answers) */

/* The times of a stat: nanoseconds on Linux, macOS (which names them differently) and Windows (winfs.h's own stat). */
#if defined(_WIN32)
#define LUNA_MTIM(info) ((info)->st_mtim)
#define LUNA_ATIM(info) ((info)->st_atim)
#define LUNA_CTIM(info) ((info)->st_ctim)
#elif defined(__APPLE__)
#define LUNA_MTIM(info) ((info)->st_mtimespec)
#define LUNA_ATIM(info) ((info)->st_atimespec)
#define LUNA_CTIM(info) ((info)->st_ctimespec)
#else
#define LUNA_MTIM(info) ((info)->st_mtim)
#define LUNA_ATIM(info) ((info)->st_atim)
#define LUNA_CTIM(info) ((info)->st_ctim)
#endif

/* The native core of @std.fs (internals/specs/std-fs.md): system calls that
 * return the error convention (internals/specs/std-conventions.md). The public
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
#ifdef _WIN32
        /* (the drive "C:" of "C:/a/b" is a root, not a directory to make) */
        int drive = p - copy == 2 && copy[1] == ':';
#else
        int drive = 0;
#endif
        if (p > copy && p[-1] != '/' && !drive) {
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
        /* ENOENT after EEXIST: a dangling link (creating through it is
         * refused by O_EXCL and opening it finds nothing: retrying would
         * never end), or a file removed in between (try to create it again). */
        struct stat info;
        if (lstat(path, &info) == 0 && S_ISLNK(info.st_mode)) {
            errno = ELOOP;
            return -1;
        }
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

#ifndef _WIN32 /* the POSIX FIFOs; Windows has its own in win32pipe.c */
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
#endif /* !_WIN32: the POSIX FIFOs (win32pipe.c on Windows) */

/* --- Metadata --------------------------------------------------------------------- */

static const char *type_name(mode_t mode) {
    if (S_ISREG(mode))
        return "file";
    if (S_ISDIR(mode))
        return "dir";
    if (S_ISLNK(mode))
        return "link";
    if (S_ISFIFO(mode))
        return "fifo";
    if (S_ISSOCK(mode))
        return "socket";
    if (S_ISCHR(mode))
        return "char";
    return "block";
}

static double seconds(struct timespec ts) {
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
}

/* Permission bits as octal text: "644", or 4 digits with setuid, setgid
 * or sticky ("4755"). */
static void push_mode(lua_State *L, mode_t mode) {
    char text[8];
    unsigned bits = (unsigned)(mode & 07777);
    snprintf(text, sizeof(text), bits > 0777 ? "%04o" : "%03o", bits);
    lua_pushstring(L, text);
}

#ifdef _WIN32
/* Is the path an AF_UNIX socket file? The C library calls it a regular file: it is a reparse point whose tag is
 * IO_REPARSE_TAG_AF_UNIX (0x80000023), which the find data carries. */
static int win_is_socket(const char *path) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return 0;
    WIN32_FIND_DATAW found;
    HANDLE h = FindFirstFileW(wide, &found);
    free(wide);
    if (h == INVALID_HANDLE_VALUE)
        return 0;
    FindClose(h);
    return (found.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) && found.dwReserved0 == 0x80000023u;
}
#endif

static void push_stat(lua_State *L, const struct stat *info, const char *path) {
    double inode = (double)info->st_ino, device = (double)info->st_dev;
#ifndef _WIN32
    (void)path;
#endif
    lua_createtable(L, 0, 11);
#ifdef _WIN32
    lua_pushstring(L, S_ISREG(info->st_mode) && win_is_socket(path) ? "socket" : type_name(info->st_mode));
#else
    lua_pushstring(L, type_name(info->st_mode));
#endif
    lua_setfield(L, -2, "type");
    lua_pushnumber(L, (lua_Number)info->st_size);
    lua_setfield(L, -2, "size");
    push_mode(L, info->st_mode);
    lua_setfield(L, -2, "mode");
    lua_pushnumber(L, seconds(LUNA_MTIM(info)));
    lua_setfield(L, -2, "mtime");
    lua_pushnumber(L, seconds(LUNA_ATIM(info)));
    lua_setfield(L, -2, "atime");
    lua_pushnumber(L, seconds(LUNA_CTIM(info)));
    lua_setfield(L, -2, "ctime");
    lua_pushnumber(L, (lua_Number)info->st_uid);
    lua_setfield(L, -2, "uid");
    lua_pushnumber(L, (lua_Number)info->st_gid);
    lua_setfield(L, -2, "gid");
    lua_pushnumber(L, (lua_Number)inode);
    lua_setfield(L, -2, "inode");
    lua_pushnumber(L, (lua_Number)device);
    lua_setfield(L, -2, "device");
    lua_pushnumber(L, (lua_Number)info->st_nlink);
    lua_setfield(L, -2, "links");
}

/* stat(path, follow, func) -> table | nil, message, code */
static int core_stat(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    int follow = lua_toboolean(L, 2);
    const char *func = luaL_checkstring(L, 3);
    struct stat info;
    if ((follow ? stat(path, &info) : lstat(path, &info)) != 0)
        return luna_std_fail_errno(L, func, path, errno);
    push_stat(L, &info, path);
    return 1;
}

/* --- Directories ------------------------------------------------------------------ */

static int compare_names(const void *a, const void *b) {
    return strcmp(*(char *const *)a, *(char *const *)b);
}

/* list(dir, func) -> {names sorted bytewise} | nil, message, code */
static int core_list(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    DIR *dir = opendir(path);
    if (!dir)
        return luna_std_fail_errno(L, func, path, errno);
    char **names = NULL;
    size_t count = 0, capacity = 0;
    int err = 0;
    for (;;) {
        errno = 0;
        struct dirent *entry = readdir(dir);
        if (!entry) {
            err = errno;
            break;
        }
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
            continue;
        if (count == capacity) {
            size_t grown = capacity ? capacity * 2 : 32;
            char **bigger = realloc(names, grown * sizeof(char *));
            if (!bigger) {
                err = ENOMEM;
                break;
            }
            names = bigger;
            capacity = grown;
        }
        if (!(names[count] = strdup(entry->d_name))) {
            err = ENOMEM;
            break;
        }
        ++count;
    }
    closedir(dir);
    if (!err) {
        qsort(names, count, sizeof(char *), compare_names);
        lua_createtable(L, (int)count, 0);
        for (size_t i = 0; i < count; ++i) {
            lua_pushstring(L, names[i]);
            lua_rawseti(L, -2, (int)i + 1);
        }
    }
    for (size_t i = 0; i < count; ++i)
        free(names[i]);
    free(names);
    if (err)
        return luna_std_fail_errno(L, func, path, err);
    return 1;
}

#ifdef _WIN32
int luna_fs_win32_unpin(const char *path); /* win32pipe.c */
#endif

/* remove(path, func) -> true | nil, message, code: a file, a link or an
 * empty directory. */
static int core_remove(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    struct stat info;
#ifdef _WIN32
    luna_fs_win32_unpin(path); /* (a FIFO: its pipe is let go, and its marker file is removed below) */
#endif
    if (lstat(path, &info) != 0)
        return luna_std_fail_errno(L, func, path, errno);
#ifdef _WIN32
    /* (a file or directory with the read-only bit cannot be removed there, where POSIX only looks at the directory
     * that holds it: the bit is cleared first, as `chmod u+w` before an `rm` would) */
    if (!(info.st_mode & _S_IWRITE))
        chmod(path, 0666);
#endif
    if (S_ISDIR(info.st_mode)) {
        if (rmdir(path) != 0)
            /* POSIX allows EEXIST for a directory that is not empty. */
            return luna_std_fail_errno(L, func, path, errno == EEXIST ? ENOTEMPTY : errno);
    } else if (unlink(path) != 0) {
        return luna_std_fail_errno(L, func, path, errno);
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* --- Moving, copying, links, attributes --------------------------------------------- */

static int ok_or_errno(lua_State *L, int result, const char *func, const char *subject) {
    if (result != 0)
        return luna_std_fail_errno(L, func, subject, errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* rename(from, to, func) */
static int core_rename(lua_State *L) {
    const char *from = luaL_checkstring(L, 1);
    const char *to = luaL_checkstring(L, 2);
    return ok_or_errno(L, rename(from, to), luaL_checkstring(L, 3), from);
}

/* copy_file(from, to, overwrite, preserve, func): the contents of a file
 * (following links). A new file gets the source's mode minus the umask;
 * `preserve` sets the exact mode and the times of the source. */
static int core_copy_file(lua_State *L) {
    const char *from = luaL_checkstring(L, 1);
    const char *to = luaL_checkstring(L, 2);
    int overwrite = lua_toboolean(L, 3);
    int preserve = lua_toboolean(L, 4);
    const char *func = luaL_checkstring(L, 5);
    int in = open(from, O_RDONLY | O_CLOEXEC);
    if (in < 0)
        return luna_std_fail_errno(L, func, from, errno);
    struct stat info;
    int stat_err = fstat(in, &info) != 0 ? errno : S_ISDIR(info.st_mode) ? EISDIR : 0;
    if (stat_err) {
        close(in);
        return luna_std_fail_errno(L, func, from, stat_err);
    }
    int flags = O_WRONLY | O_CREAT | O_CLOEXEC | (overwrite ? O_TRUNC : O_EXCL);
    int out = open(to, flags, info.st_mode & 0777);
    if (out < 0) {
        int err = errno;
        close(in);
        return luna_std_fail_errno(L, func, to, err);
    }
    char buffer[65536];
    const char *failed = NULL;
    int err = 0;
    for (;;) {
        ssize_t n = read(in, buffer, sizeof(buffer));
        if (n < 0) {
            if (errno == EINTR)
                continue;
            err = errno;
            failed = from;
            break;
        }
        if (n == 0)
            break;
        if ((err = write_all(out, buffer, (size_t)n)) != 0) {
            failed = to;
            break;
        }
    }
    if (!err && preserve) {
        struct timespec times[2] = {LUNA_ATIM(&info), LUNA_MTIM(&info)};
        if (fchmod(out, info.st_mode & 07777) != 0 || futimens(out, times) != 0) {
            err = errno;
            failed = to;
        }
    }
    close(in);
    if (close(out) != 0 && !err) {
        err = errno;
        failed = to;
    }
    if (err)
        return luna_std_fail_errno(L, func, failed, err);
    lua_pushboolean(L, 1);
    return 1;
}

/* symlink(target, link, func) */
static int core_symlink(lua_State *L) {
    const char *target = luaL_checkstring(L, 1);
    const char *link = luaL_checkstring(L, 2);
    return ok_or_errno(L, symlink(target, link), luaL_checkstring(L, 3), link);
}

/* readlink(link, func) -> target */
static int core_readlink(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    char target[PATH_MAX];
    ssize_t n = readlink(path, target, sizeof(target));
    if (n < 0)
        return luna_std_fail_errno(L, func, path, errno);
    if ((size_t)n == sizeof(target))
        return luna_std_fail_errno(L, func, path, ENAMETOOLONG);
    lua_pushlstring(L, target, (size_t)n);
    return 1;
}

/* link(existing, new, func) */
static int core_link(lua_State *L) {
    const char *existing = luaL_checkstring(L, 1);
    const char *created = luaL_checkstring(L, 2);
    return ok_or_errno(L, link(existing, created), luaL_checkstring(L, 3), created);
}

/* chmod(path, mode, func) */
static int core_chmod(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    mode_t mode = (mode_t)luaL_checkinteger(L, 2);
    return ok_or_errno(L, chmod(path, mode), luaL_checkstring(L, 3), path);
}

/* touch(path, mtime, func): creates an empty file if missing; sets the
 * access and modification times to `mtime` (seconds), or now if nil. */
static int core_touch(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    int now = lua_isnil(L, 2);
    double mtime = now ? 0 : luaL_checknumber(L, 2);
    const char *func = luaL_checkstring(L, 3);
#ifdef _WIN32
    /* (times are set through a handle that asks only to write attributes: it works on directories and on read-only
     * files, as utimensat does; a missing file is created first) */
    struct timespec stamps[2];
    if (now) {
        stamps[0].tv_nsec = stamps[1].tv_nsec = UTIME_NOW;
        stamps[0].tv_sec = stamps[1].tv_sec = 0;
    } else {
        double whole = floor(mtime);
        stamps[0].tv_sec = (time_t)whole;
        stamps[0].tv_nsec = (long)llround((mtime - whole) * 1e9);
        if (stamps[0].tv_nsec >= 1000000000L) {
            stamps[0].tv_sec += 1;
            stamps[0].tv_nsec -= 1000000000L;
        }
        stamps[1] = stamps[0];
    }
    int stamped = luna_utimens_path(path, stamps);
    if (stamped != 0 && errno == ENOENT) {
        int created = open(path, O_WRONLY | O_CREAT | O_CLOEXEC, 0666);
        if (created < 0)
            return luna_std_fail_errno(L, func, path, errno);
        close(created);
        stamped = luna_utimens_path(path, stamps);
    }
    if (stamped != 0)
        return luna_std_fail_errno(L, func, path, errno);
    lua_pushboolean(L, 1);
    return 1;
#endif
    int fd = open(path, O_WRONLY | O_CREAT | O_CLOEXEC, 0666);
    if (fd < 0 && errno == EISDIR)
        fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0)
        return luna_std_fail_errno(L, func, path, errno);
    struct timespec times[2];
    if (now) {
        times[0].tv_nsec = times[1].tv_nsec = UTIME_NOW;
        times[0].tv_sec = times[1].tv_sec = 0;
    } else {
        double whole = floor(mtime);
        times[0].tv_sec = (time_t)whole;
        times[0].tv_nsec = (long)llround((mtime - whole) * 1e9);
        if (times[0].tv_nsec >= 1000000000L) {
            times[0].tv_sec += 1;
            times[0].tv_nsec -= 1000000000L;
        }
        times[1] = times[0];
    }
    int result = futimens(fd, times);
    int err = errno;
    close(fd);
    if (result != 0)
        return luna_std_fail_errno(L, func, path, err);
    lua_pushboolean(L, 1);
    return 1;
}

/* --- Paths on disk ------------------------------------------------------------------ */

/* realpath(path, func) */
static int core_realpath(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    char *resolved = realpath(path, NULL);
    if (!resolved)
        return luna_std_fail_errno(L, func, path, errno);
    lua_pushstring(L, resolved);
    free(resolved);
    return 1;
}

/* cwd(func) */
static int core_cwd(lua_State *L) {
    const char *func = luaL_checkstring(L, 1);
    char *cwd = getcwd(NULL, 0);
    if (!cwd)
        return luna_std_fail_errno(L, func, ".", errno);
    lua_pushstring(L, cwd);
    free(cwd);
    return 1;
}

/* temp(dir, prefix, suffix, is_dir, func) -> path: a new file (0600) or
 * directory (0700) named <dir>/<prefix><10 random characters><suffix>,
 * created exclusively. */
static int core_temp(lua_State *L) {
    const char *dir = luaL_checkstring(L, 1);
    const char *prefix = luaL_checkstring(L, 2);
    const char *suffix = luaL_checkstring(L, 3);
    int is_dir = lua_toboolean(L, 4);
    const char *func = luaL_checkstring(L, 5);
    static const char alphabet[] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
    for (int attempt = 0; attempt < 100; ++attempt) {
        unsigned char random[10];
        if (luna_os_random(random, sizeof(random)) != 0)
            return luna_std_fail_errno(L, func, dir, errno);
        char name[11];
        for (size_t i = 0; i < sizeof(random); ++i)
            name[i] = alphabet[random[i] % (sizeof(alphabet) - 1)];
        name[10] = '\0';
        lua_pushfstring(L, "%s/%s%s%s", dir, prefix, name, suffix);
        const char *path = lua_tostring(L, -1);
        int result;
        if (is_dir) {
            result = mkdir(path, 0700);
        } else {
            result = open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
            if (result >= 0)
                close(result);
        }
        if (result >= 0)
            return 1;
        if (errno != EEXIST)
            return luna_std_fail_errno(L, func, path, errno);
        lua_pop(L, 1);
    }
    return luna_std_fail_errno(L, func, dir, EEXIST);
}

/* --- Patterns ---------------------------------------------------------------------- */

/* match(pattern, name, period) -> boolean: one path component against a
 * glob component (std/glob.h, shared with @std.pattern and @std.embed);
 * with `period` a leading '.' must be matched explicitly. */
static int core_match(lua_State *L) {
    size_t pn, sn;
    const char *pattern = luaL_checklstring(L, 1, &pn);
    const char *name = luaL_checklstring(L, 2, &sn);
    lua_pushboolean(L, luna_glob_match_component(pattern, pn, name, sn, lua_toboolean(L, 3) ? LUNA_GLOB_PERIOD : 0));
    return 1;
}

/* glob_check(pattern) -> nil | what is wrong with it */
static int core_glob_check(lua_State *L) {
    const char *problem = luna_glob_check(luaL_checkstring(L, 1));
    if (problem)
        lua_pushstring(L, problem);
    else
        lua_pushnil(L);
    return 1;
}

static int push_alternative(const char *text, size_t length, void *data) {
    lua_State *L = (lua_State *)data;
    lua_pushlstring(L, text, length);
    lua_rawseti(L, -2, (int)lua_objlen(L, -2) + 1);
    return 0;
}

/* glob_expand(pattern) -> {alternatives} | nil, message: braces expanded */
static int core_glob_expand(lua_State *L) {
    lua_newtable(L);
    int status = luna_glob_expand(luaL_checkstring(L, 1), push_alternative, L);
    if (status == -1) {
        lua_pushnil(L);
        lua_pushfstring(L, "more than %d alternatives", LUNA_GLOB_MAX_EXPANSIONS);
        return 2;
    }
    if (status != 0)
        return luaL_error(L, "fs.glob: out of memory");
    return 1;
}

static int compare_strings(const void *a, const void *b) {
    const char *const *x = a, *const *y = b;
    return strcmp(*x, *y);
}

/* sort(array) -> array: strings sorted bytewise in place, whatever the
 * locale (Lua's `<` on strings uses strcoll). */
static int core_sort(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    int count = (int)lua_objlen(L, 1);
    const char **items = (const char **)lua_newuserdata(L, sizeof(char *) * (size_t)(count ? count : 1));
    for (int i = 1; i <= count; ++i) {
        lua_rawgeti(L, 1, i);
        luaL_argcheck(L, lua_type(L, -1) == LUA_TSTRING, 1, "strings expected");
        items[i - 1] = lua_tostring(L, -1); /* alive: the table references it */
        lua_pop(L, 1);
    }
    qsort(items, (size_t)count, sizeof(char *), compare_strings);
    for (int i = 1; i <= count; ++i) {
        lua_pushstring(L, items[i - 1]);
        lua_rawseti(L, 1, i);
    }
    lua_settop(L, 1);
    return 1;
}

/* --- Open files --------------------------------------------------------------------- */

/* A file object wraps a C `FILE *`: the same buffered streams `print` and
 * `io` use, so their output keeps program order (internals/specs/std-fs.md). */
#define FILE_TYPE "std.fs.file"

enum { LAST_NONE, LAST_READ, LAST_WRITE };

typedef struct {
    FILE *stream;  /* NULL once closed */
    char *path;    /* as opened, or "<stdin>"... */
    int readable;
    int writable;
    int standard;  /* stdin, stdout, stderr: never closed */
    int last;      /* C needs a seek or flush between reading and writing */
} File;

static File *check_file(lua_State *L) {
    File *file = (File *)luaL_checkudata(L, 1, FILE_TYPE);
    if (!file->stream)
        luaL_error(L, "attempt to use a closed file (%s)", file->path);
    return file;
}

static void prepare(lua_State *L, File *file, int op, const char *what) {
    if (op == LAST_READ && !file->readable)
        luaL_error(L, "file:%s: %s is not open for reading", what, file->path);
    if (op == LAST_WRITE && !file->writable)
        luaL_error(L, "file:%s: %s is not open for writing", what, file->path);
    if (file->last != LAST_NONE && file->last != op) {
        if (file->last == LAST_WRITE)
            fflush(file->stream);
        if (!file->standard)
            fseeko(file->stream, 0, SEEK_CUR);
    }
    file->last = op;
    clearerr(file->stream);
}

static int file_fail(lua_State *L, File *file, const char *what, int err) {
    lua_pushfstring(L, "file:%s", what);
    return luna_std_fail_errno(L, lua_tostring(L, -1), file->path, err ? err : EIO);
}

static File *new_file(lua_State *L, FILE *stream, const char *path, int readable, int writable, int standard) {
    File *file = (File *)lua_newuserdata(L, sizeof(File));
    memset(file, 0, sizeof(*file));
    file->path = strdup(path);
    if (!file->path)
        luaL_error(L, "out of memory");
    file->stream = stream;
    file->readable = readable;
    file->writable = writable;
    file->standard = standard;
    luaL_getmetatable(L, FILE_TYPE);
    lua_setmetatable(L, -2);
    return file;
}

/* file:read(n) -> up to n bytes | nil at the end of the file | nil, message, code */
static int file_read(lua_State *L) {
    File *file = check_file(L);
    lua_Integer n = luaL_checkinteger(L, 2);
    luaL_argcheck(L, n > 0, 2, "must be greater than 0");
    prepare(L, file, LAST_READ, "read");
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    size_t total = 0;
    while ((lua_Integer)total < n) {
        size_t want = (size_t)(n - (lua_Integer)total);
        if (want > LUAL_BUFFERSIZE)
            want = LUAL_BUFFERSIZE;
        size_t got = fread(luaL_prepbuffer(&b), 1, want, file->stream);
        luaL_addsize(&b, got);
        total += got;
        if (got < want)
            break;
    }
    if (ferror(file->stream))
        return file_fail(L, file, "read", errno);
    luaL_pushresult(&b);
    if (total == 0) {
        lua_pushnil(L);
        return 1;
    }
    return 1;
}

/* Reads a line without its '\n' into a new string on the stack. Returns 1,
 * 0 at the end of the file (nothing pushed), or -1 on error (errno). */
static int read_line(lua_State *L, File *file) {
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    int c, any = 0;
    while ((c = getc(file->stream)) != EOF) {
        any = 1;
        if (c == '\n')
            break;
        luaL_addchar(&b, (char)c);
    }
    if (ferror(file->stream)) {
        int err = errno;
        luaL_pushresult(&b);
        lua_pop(L, 1);
        errno = err;
        return -1;
    }
    luaL_pushresult(&b);
    if (!any) {
        lua_pop(L, 1);
        return 0;
    }
    return 1;
}

/* file:read_line() -> line | nil at the end of the file | nil, message, code */
static int file_read_line(lua_State *L) {
    File *file = check_file(L);
    prepare(L, file, LAST_READ, "read_line");
    int result = read_line(L, file);
    if (result < 0)
        return file_fail(L, file, "read_line", errno);
    if (result == 0)
        lua_pushnil(L);
    return 1;
}

/* file:read_all() -> the rest ("" at the end) | nil, message, code */
static int file_read_all(lua_State *L) {
    File *file = check_file(L);
    prepare(L, file, LAST_READ, "read_all");
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    size_t got;
    do {
        got = fread(luaL_prepbuffer(&b), 1, LUAL_BUFFERSIZE, file->stream);
        luaL_addsize(&b, got);
    } while (got == LUAL_BUFFERSIZE);
    if (ferror(file->stream))
        return file_fail(L, file, "read_all", errno);
    luaL_pushresult(&b);
    return 1;
}

/* Iterator of file:lines(): the file is its upvalue; errors raise. */
static int lines_next(lua_State *L) {
    File *file = (File *)lua_touserdata(L, lua_upvalueindex(1));
    if (!file->stream)
        return luaL_error(L, "attempt to use a closed file (%s)", file->path);
    prepare(L, file, LAST_READ, "lines");
    int result = read_line(L, file);
    if (result < 0)
        return luaL_error(L, "file:lines: %s: %s", file->path, strerror(errno));
    if (result == 0)
        lua_pushnil(L);
    return 1;
}

/* file:lines() -> iterator over the remaining lines */
static int file_lines(lua_State *L) {
    File *file = check_file(L);
    if (!file->readable)
        return luaL_error(L, "file:lines: %s is not open for reading", file->path);
    lua_pushvalue(L, 1);
    lua_pushcclosure(L, lines_next, 1);
    return 1;
}

/* file:write(...) -> true | nil, message, code. Strings and numbers. */
static int file_write(lua_State *L) {
    File *file = check_file(L);
    int top = lua_gettop(L);
    for (int i = 2; i <= top; ++i) {
        int type = lua_type(L, i);
        luaL_argcheck(L, type == LUA_TSTRING || type == LUA_TNUMBER, i, "string or number expected");
    }
    prepare(L, file, LAST_WRITE, "write");
    for (int i = 2; i <= top; ++i) {
        size_t size;
        const char *data;
        char number[LUAI_MAXNUMBER2STR];
        if (lua_type(L, i) == LUA_TNUMBER) {
            size = (size_t)lua_number2str(number, lua_tonumber(L, i));
            data = number;
        } else {
            data = lua_tolstring(L, i, &size);
        }
        if (size > 0 && fwrite(data, 1, size, file->stream) != size)
            return file_fail(L, file, "write", errno);
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* file:seek(offset?, whence?) -> position | nil, message, code */
static int file_seek(lua_State *L) {
    static const char *const names[] = {"set", "current", "end", NULL};
    static const int modes[] = {SEEK_SET, SEEK_CUR, SEEK_END};
    File *file = check_file(L);
    lua_Number offset = luaL_optnumber(L, 2, 0);
    int whence = modes[luaL_checkoption(L, 3, "set", names)];
    if (file->last == LAST_WRITE)
        fflush(file->stream);
    file->last = LAST_NONE;
    if (fseeko(file->stream, (off_t)offset, whence) != 0)
        return file_fail(L, file, "seek", errno);
    off_t position = ftello(file->stream);
    if (position < 0)
        return file_fail(L, file, "seek", errno);
    lua_pushnumber(L, (lua_Number)position);
    return 1;
}

/* file:flush() -> true | nil, message, code */
static int file_flush(lua_State *L) {
    File *file = check_file(L);
    if (fflush(file->stream) != 0)
        return file_fail(L, file, "flush", errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* file:sync() -> true once the data is on disk | nil, message, code */
static int file_sync(lua_State *L) {
    File *file = check_file(L);
    if (fflush(file->stream) != 0 || fsync(fileno(file->stream)) != 0)
        return file_fail(L, file, "sync", errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* file:stat() -> like fs.stat, for the open file */
static int file_stat(lua_State *L) {
    File *file = check_file(L);
    struct stat info;
    if (fstat(fileno(file->stream), &info) != 0)
        return file_fail(L, file, "stat", errno);
    push_stat(L, &info, file->path);
    return 1;
}

/* file:fd() -> its descriptor (for terminal and system calls) */
static int file_fd(lua_State *L) {
    File *file = check_file(L);
    lua_pushinteger(L, fileno(file->stream));
    return 1;
}

/* file:is_terminal() -> boolean */
static int file_is_terminal(lua_State *L) {
    File *file = check_file(L);
    lua_pushboolean(L, isatty(fileno(file->stream)));
    return 1;
}

/* file:close() -> true (also when already closed) | nil, message, code */
static int file_close(lua_State *L) {
    File *file = (File *)luaL_checkudata(L, 1, FILE_TYPE);
    if (file->standard)
        return luna_std_fail(L, "file:close", "invalid", "%s: the standard streams cannot be closed", file->path);
    if (!file->stream) {
        lua_pushboolean(L, 1);
        return 1;
    }
    int result = fclose(file->stream);
    int err = errno;
    file->stream = NULL;
    if (result != 0)
        return file_fail(L, file, "close", err);
    lua_pushboolean(L, 1);
    return 1;
}

static int file_gc(lua_State *L) {
    File *file = (File *)luaL_checkudata(L, 1, FILE_TYPE);
    if (file->stream && !file->standard)
        fclose(file->stream);
    file->stream = NULL;
    free(file->path);
    file->path = NULL;
    return 0;
}

static int file_tostring(lua_State *L) {
    File *file = (File *)luaL_checkudata(L, 1, FILE_TYPE);
    if (file->stream)
        lua_pushfstring(L, "fs.file (%s)", file->path);
    else
        lua_pushfstring(L, "fs.file (%s, closed)", file->path);
    return 1;
}

/* __index: `path`, or a method (the method table is the upvalue). */
static int file_index(lua_State *L) {
    File *file = (File *)luaL_checkudata(L, 1, FILE_TYPE);
    const char *key = lua_tostring(L, 2);
    if (key && strcmp(key, "path") == 0) {
        lua_pushstring(L, file->path);
        return 1;
    }
    lua_pushvalue(L, 2);
    lua_rawget(L, lua_upvalueindex(1));
    return 1;
}

/* Opens `path` with `flags`. When it creates the file, an explicit mode
 * (>= 0) is applied exactly. Returns a descriptor or -1 (errno). */
static int open_mode(const char *path, int flags, int mode) {
    if (!(flags & O_CREAT))
        return open(path, flags);
    for (;;) {
        int fd = open(path, flags | O_EXCL, mode >= 0 ? (mode_t)mode : 0666);
        if (fd >= 0) {
            if (mode >= 0 && fchmod(fd, (mode_t)mode) != 0) {
                int err = errno;
                close(fd);
                errno = err;
                return -1;
            }
            return fd;
        }
        if (errno != EEXIST || (flags & O_EXCL))
            return -1;
        fd = open(path, flags & ~O_CREAT);
        if (fd >= 0 || errno != ENOENT)
            return fd;
    }
}

/* open(path, how, mode, parents, func) -> file | nil, message, code.
 * `how` is checked by fs.lua: r, w, a, rw or x. */
static int core_open(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *how = luaL_checkstring(L, 2);
    int mode = opt_mode(L, 3);
    int parents = lua_toboolean(L, 4);
    const char *func = luaL_checkstring(L, 5);
    int flags, readable = 0, writable = 1;
    const char *stdio_mode;
    if (strcmp(how, "r") == 0) {
        flags = O_RDONLY, readable = 1, writable = 0, stdio_mode = "rb";
    } else if (strcmp(how, "w") == 0) {
        flags = O_WRONLY | O_CREAT | O_TRUNC, stdio_mode = "wb";
    } else if (strcmp(how, "a") == 0) {
        flags = O_WRONLY | O_CREAT | O_APPEND, stdio_mode = "ab";
    } else if (strcmp(how, "rw") == 0) {
        flags = O_RDWR, readable = 1, stdio_mode = "r+b";
    } else if (strcmp(how, "x") == 0) {
        flags = O_WRONLY | O_CREAT | O_EXCL, stdio_mode = "wb";
    } else {
        return luaL_argerror(L, 2, "invalid how");
    }
    if (parents && (flags & O_CREAT)) {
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
    int fd = open_mode(path, flags | O_CLOEXEC, mode);
    if (fd < 0)
        return luna_std_fail_errno(L, func, path, errno);
    struct stat info;
    if (fstat(fd, &info) == 0 && S_ISDIR(info.st_mode)) {
        close(fd);
        return luna_std_fail_errno(L, func, path, EISDIR);
    }
    FILE *stream = fdopen(fd, stdio_mode);
    if (!stream) {
        int err = errno;
        close(fd);
        return luna_std_fail_errno(L, func, path, err);
    }
    new_file(L, stream, path, readable, writable, 0);
    return 1;
}

/* stream(n) -> the file object of stdin (0), stdout (1) or stderr (2) */
static int core_stream(lua_State *L) {
    int n = (int)luaL_checkinteger(L, 1);
    luaL_argcheck(L, n >= 0 && n <= 2, 1, "0, 1 or 2");
    static const char *const names[] = {"<stdin>", "<stdout>", "<stderr>"};
    FILE *streams[] = {stdin, stdout, stderr};
    new_file(L, streams[n], names[n], n == 0, n != 0, 1);
    return 1;
}

/* --- Watching ----------------------------------------------------------------------- */

/* clock() -> seconds of a monotonic clock (fs.watch's batches) */
static int core_clock(lua_State *L) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    lua_pushnumber(L, (lua_Number)ts.tv_sec + (lua_Number)ts.tv_nsec / 1e9);
    return 1;
}

/* pause(seconds): sleeps, resuming when interrupted */
static int core_pause(lua_State *L) {
    double seconds = luaL_checknumber(L, 1);
    if (seconds > 0) {
        struct timespec left;
        double whole = floor(seconds);
        left.tv_sec = (time_t)whole;
        left.tv_nsec = (long)((seconds - whole) * 1e9);
        while (nanosleep(&left, &left) != 0 && errno == EINTR) {
        }
    }
    return 0;
}

#if defined(_WIN32)
/* ReadDirectoryChangesW, for fs.watch: one overlapped read per watched directory, all signalling one event that
 * @std.async can wait on (`fd`). Like inotify here it is only a wake-up: fs.lua rescans what it watches. */
#define NOTIFY_TYPE "std.fs.notify"
#define WATCH_BYTES 65536
#define WATCH_FILTER                                                                                             \
    (FILE_NOTIFY_CHANGE_FILE_NAME | FILE_NOTIFY_CHANGE_DIR_NAME | FILE_NOTIFY_CHANGE_ATTRIBUTES |               \
     FILE_NOTIFY_CHANGE_SIZE | FILE_NOTIFY_CHANGE_LAST_WRITE | FILE_NOTIFY_CHANGE_CREATION)

typedef struct {
    HANDLE dir;
    OVERLAPPED overlapped;
    DWORD *buffer;
    int id;
    int armed; /* a read is pending (or completed and not yet taken) */
} Watch;

typedef struct {
    HANDLE event; /* NULL once closed */
    Watch **watches;
    int count;
    int capacity;
    int next;
} Notify;

static Notify *check_notify(lua_State *L) {
    Notify *n = (Notify *)luaL_checkudata(L, 1, NOTIFY_TYPE);
    if (!n->event)
        luaL_error(L, "attempt to use a closed watcher");
    return n;
}

static int watch_arm(Notify *n, Watch *w) {
    memset(&w->overlapped, 0, sizeof w->overlapped);
    w->overlapped.hEvent = n->event;
    w->armed = ReadDirectoryChangesW(w->dir, w->buffer, WATCH_BYTES, FALSE, WATCH_FILTER, NULL, &w->overlapped, NULL);
    return w->armed;
}

/* Cancels the pending read and waits until the system is done with the buffer (a shared event cannot be waited on for
 * that: another watch may have set it), then frees everything. A read that never completes keeps its buffer. */
static void watch_free(Watch *w) {
    int released = 1;
    if (w->armed) {
        CancelIoEx(w->dir, &w->overlapped);
        for (int tries = 0; !HasOverlappedIoCompleted(&w->overlapped); ++tries) {
            if (tries > 2000) {
                released = 0;
                break;
            }
            Sleep(1);
        }
    }
    CloseHandle(w->dir);
    if (released)
        free(w->buffer);
    free(w);
}

/* notify() -> handle | nil, message, code */
static int core_notify(lua_State *L) {
    HANDLE event = CreateEventW(NULL, TRUE, FALSE, NULL);
    if (!event)
        return luna_std_fail_errno(L, "fs.watch", "ReadDirectoryChangesW", ENOMEM);
    Notify *n = (Notify *)lua_newuserdata(L, sizeof(Notify));
    memset(n, 0, sizeof *n);
    n->event = event;
    n->next = 1;
    luaL_getmetatable(L, NOTIFY_TYPE);
    lua_setmetatable(L, -2);
    return 1;
}

/* handle:add(dir) -> watch id | nil, message, code */
static int notify_add(lua_State *L) {
    Notify *n = check_notify(L);
    const char *dir = luaL_checkstring(L, 2);
    wchar_t *wide = luna_widen(dir);
    if (!wide)
        return luna_std_fail_errno(L, "fs.watch", dir, errno);
    DWORD attributes = GetFileAttributesW(wide);
    if (attributes != INVALID_FILE_ATTRIBUTES && !(attributes & FILE_ATTRIBUTE_DIRECTORY)) {
        free(wide);
        return luna_std_fail_errno(L, "fs.watch", dir, ENOTDIR);
    }
    HANDLE handle = CreateFileW(wide, FILE_LIST_DIRECTORY, LUNA_WINFS_SHARE, NULL, OPEN_EXISTING,
                                FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OVERLAPPED, NULL);
    if (handle == INVALID_HANDLE_VALUE) {
        int err = luna_winfs_errno(GetLastError(), wide);
        free(wide);
        return luna_std_fail_errno(L, "fs.watch", dir, err);
    }
    free(wide);
    Watch *w = (Watch *)calloc(1, sizeof *w);
    if (w)
        w->buffer = (DWORD *)malloc(WATCH_BYTES);
    if (n->count == n->capacity && w) {
        int grown = n->capacity ? n->capacity * 2 : 8;
        Watch **bigger = (Watch **)realloc(n->watches, (size_t)grown * sizeof(Watch *));
        if (bigger) {
            n->watches = bigger;
            n->capacity = grown;
        } else {
            free(w->buffer);
            free(w);
            w = NULL;
        }
    }
    if (!w || !w->buffer) {
        CloseHandle(handle);
        return luna_std_fail_errno(L, "fs.watch", dir, ENOMEM);
    }
    w->dir = handle;
    w->id = n->next++;
    if (!watch_arm(n, w)) {
        int err = luna_winfs_errno(GetLastError(), NULL);
        CloseHandle(handle);
        free(w->buffer);
        free(w);
        return luna_std_fail_errno(L, "fs.watch", dir, err);
    }
    n->watches[n->count++] = w;
    lua_pushinteger(L, w->id);
    return 1;
}

/* handle:rm(wd): a watch that is already gone is fine */
static int notify_rm(lua_State *L) {
    Notify *n = check_notify(L);
    int id = (int)luaL_checkinteger(L, 2);
    for (int i = 0; i < n->count; ++i) {
        if (n->watches[i]->id == id) {
            watch_free(n->watches[i]);
            n->watches[i] = n->watches[--n->count];
            break;
        }
    }
    return 0;
}

/* Takes what completed and reads again; 1 if there was any. A directory that was removed or renamed completes with an
 * error and stays unarmed: the rescan finds it gone. */
static int notify_service(Notify *n) {
    int any = 0;
    for (int i = 0; i < n->count; ++i) {
        Watch *w = n->watches[i];
        if (!w->armed || !HasOverlappedIoCompleted(&w->overlapped))
            continue;
        DWORD bytes;
        BOOL ok = GetOverlappedResult(w->dir, &w->overlapped, &bytes, FALSE);
        any = 1;
        w->armed = 0;
        if (ok)
            watch_arm(n, w);
    }
    return any;
}

/* handle:wait(seconds|nil) -> true when events arrived, false on timeout */
static int notify_wait(lua_State *L) {
    Notify *n = check_notify(L);
    DWORD ms = INFINITE;
    if (!lua_isnoneornil(L, 2)) {
        double seconds = luaL_checknumber(L, 2);
        ms = seconds <= 0 ? 0 : seconds > 86400 ? 86400000 : (DWORD)(seconds * 1000 + 0.999);
    }
    ResetEvent(n->event);
    if (notify_service(n)) {
        lua_pushboolean(L, 1);
        return 1;
    }
    if (WaitForSingleObject(n->event, ms) == WAIT_OBJECT_0) {
        ResetEvent(n->event);
        lua_pushboolean(L, notify_service(n));
        return 1;
    }
    lua_pushboolean(L, 0);
    return 1;
}

/* handle:fd() -> the event's handle (for @std.async to wait on) */
static int notify_fd(lua_State *L) {
    lua_pushinteger(L, (lua_Integer)(intptr_t)check_notify(L)->event);
    return 1;
}

static int notify_close(lua_State *L) {
    Notify *n = (Notify *)luaL_checkudata(L, 1, NOTIFY_TYPE);
    if (n->event) {
        for (int i = 0; i < n->count; ++i)
            watch_free(n->watches[i]);
        free(n->watches);
        n->watches = NULL;
        n->count = n->capacity = 0;
        CloseHandle(n->event);
        n->event = NULL;
    }
    return 0;
}

static void register_notify_type(lua_State *L) {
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
#elif !defined(__linux__)
/* No system notifications here (macOS): fs.watch polls, as it does whenever core.notify() fails. */
static int core_notify(lua_State *L) {
    return luna_std_fail(L, "fs.watch", "unsupported", "the system's notifications are not used on this platform");
}
static void register_notify_type(lua_State *L) {
    (void)L;
}
#else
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
static int core_notify(lua_State *L) {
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

static void register_notify_type(lua_State *L) {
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
#endif

static void register_file_type(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"close", file_close}, {"flush", file_flush},         {"lines", file_lines},
        {"fd", file_fd},       {"is_terminal", file_is_terminal},
        {"read", file_read},   {"read_all", file_read_all},   {"read_line", file_read_line},
        {"seek", file_seek},   {"stat", file_stat},           {"sync", file_sync},
        {"write", file_write}, {NULL, NULL},
    };
    luaL_newmetatable(L, FILE_TYPE);
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_pushcclosure(L, file_index, 1);
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, file_gc);
    lua_setfield(L, -2, "__gc");
    lua_pushcfunction(L, file_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_pop(L, 1);
}

/* --- Process start (the bridge's liveness) ------------------------------------------- */

#ifdef _WIN32
void luna_fs_win32_fifo_register(lua_State *L); /* win32pipe.c */
int luna_fs_win32_unpin(const char *path);
#endif

/* process_start(pid) -> text | nil: when the process started, as text that tells it from another process that
 * reused its pid. Linux: nil (the bridge reads /proc/<pid>/stat itself). macOS: the kernel's start time, as the
 * text `ps -o lstart=` prints in the C locale. Windows: the creation time, as a decimal FILETIME. */
static int core_process_start(lua_State *L) {
    lua_Integer pid = luaL_checkinteger(L, 1);
#if defined(_WIN32)
    HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, (DWORD)pid);
    FILETIME created, exited, kernel, user;
    if (!process || !GetProcessTimes(process, &created, &exited, &kernel, &user)) {
        if (process)
            CloseHandle(process);
        lua_pushnil(L);
        return 1;
    }
    CloseHandle(process);
    uint64_t ticks = ((uint64_t)created.dwHighDateTime << 32) | (uint64_t)created.dwLowDateTime;
    char digits[24];
    size_t at = sizeof digits - 1;
    digits[at] = '\0';
    do {
        digits[--at] = (char)('0' + (ticks % 10));
        ticks /= 10;
    } while (ticks > 0);
    lua_pushstring(L, digits + at);
#elif defined(__APPLE__)
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, (int)pid};
    struct kinfo_proc info;
    size_t size = sizeof info;
    if (sysctl(mib, 4, &info, &size, NULL, 0) != 0 || size < sizeof info || info.kp_proc.p_pid != (pid_t)pid) {
        lua_pushnil(L);
        return 1;
    }
    time_t seconds = (time_t)info.kp_proc.p_starttime.tv_sec;
    struct tm when;
    char text[64];
    if (!localtime_r(&seconds, &when) || strftime(text, sizeof text, "%a %b %e %H:%M:%S %Y", &when) == 0) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushstring(L, text);
#else
    (void)pid;
    lua_pushnil(L);
#endif
    return 1;
}

int luaopen_std_fs_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"chmod", core_chmod},         {"copy_file", core_copy_file}, {"cwd", core_cwd},
        {"link", core_link},           {"list", core_list},           {"mkdir", core_mkdir},
        {"read", core_read},           {"readlink", core_readlink},   {"realpath", core_realpath},
        {"remove", core_remove},       {"rename", core_rename},       {"stat", core_stat},
        {"symlink", core_symlink},     {"temp", core_temp},           {"touch", core_touch},
        {"write", core_write},         {"open", core_open},           {"stream", core_stream},
        {"match", core_match},         {"glob_check", core_glob_check}, {"glob_expand", core_glob_expand},         {"sort", core_sort},           {"clock", core_clock},
        {"pause", core_pause},         {"notify", core_notify},       {"process_start", core_process_start},
#ifndef _WIN32
        {"mkfifo", core_mkfifo},       {"fifo_open", core_fifo_open},
#endif
        {NULL, NULL},
    };
    register_file_type(L);
    register_notify_type(L);
#ifndef _WIN32
    register_fifo_type(L);
#endif
    lua_newtable(L);
    luaL_register(L, NULL, functions);
#if defined(__linux__)
    lua_pushliteral(L, "inotify");
    lua_setfield(L, -2, "notify_backend");
#elif defined(_WIN32)
    lua_pushliteral(L, "notify"); /* ReadDirectoryChangesW */
    lua_setfield(L, -2, "notify_backend");
#endif
#ifdef _WIN32
    luna_fs_win32_fifo_register(L);
#endif
    return 1;
}
