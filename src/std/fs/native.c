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

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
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

static void push_stat(lua_State *L, const struct stat *info) {
    lua_createtable(L, 0, 11);
    lua_pushstring(L, type_name(info->st_mode));
    lua_setfield(L, -2, "type");
    lua_pushnumber(L, (lua_Number)info->st_size);
    lua_setfield(L, -2, "size");
    push_mode(L, info->st_mode);
    lua_setfield(L, -2, "mode");
    lua_pushnumber(L, seconds(info->st_mtim));
    lua_setfield(L, -2, "mtime");
    lua_pushnumber(L, seconds(info->st_atim));
    lua_setfield(L, -2, "atime");
    lua_pushnumber(L, seconds(info->st_ctim));
    lua_setfield(L, -2, "ctime");
    lua_pushnumber(L, (lua_Number)info->st_uid);
    lua_setfield(L, -2, "uid");
    lua_pushnumber(L, (lua_Number)info->st_gid);
    lua_setfield(L, -2, "gid");
    lua_pushnumber(L, (lua_Number)info->st_ino);
    lua_setfield(L, -2, "inode");
    lua_pushnumber(L, (lua_Number)info->st_dev);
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
    push_stat(L, &info);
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

/* remove(path, func) -> true | nil, message, code: a file, a link or an
 * empty directory. */
static int core_remove(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    struct stat info;
    if (lstat(path, &info) != 0)
        return luna_std_fail_errno(L, func, path, errno);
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
        struct timespec times[2] = {info.st_atim, info.st_mtim};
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
        if (getentropy(random, sizeof(random)) != 0)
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

int luaopen_std_fs_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"chmod", core_chmod},         {"copy_file", core_copy_file}, {"cwd", core_cwd},
        {"link", core_link},           {"list", core_list},           {"mkdir", core_mkdir},
        {"read", core_read},           {"readlink", core_readlink},   {"realpath", core_realpath},
        {"remove", core_remove},       {"rename", core_rename},       {"stat", core_stat},
        {"symlink", core_symlink},     {"temp", core_temp},           {"touch", core_touch},
        {"write", core_write},         {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
