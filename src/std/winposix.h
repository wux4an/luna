/*
 *  ______________________________________
 * / luna/src/std/winposix.h              \
 * |                                      |
 * | The POSIX calls @std's files make,   |
 * | on Windows (mingw-w64)               |
 * |                                      |
 * | License: MPL 2.0                     |
 * |                                      |
 * \ Copyright (c) 2026 wux4an            /
 *  --------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_WINPOSIX_H
#define LUNA_STD_WINPOSIX_H

/* Windows (mingw-w64's C runtime over the UCRT) has most of what a file module needs under other names, and lacks
 * the rest: links, modes, descriptors that survive exec, FIFOs. This maps what has a counterpart and gives the
 * rest a harmless answer (a link is a file that is not a link, a mode is the read-only bit), so the same code
 * serves every system; what has no sense on Windows is refused by the module with the code `unsupported`.
 * Header-only and static, like errors.h. Only included where _WIN32 is defined. */
#ifdef _WIN32

#include <direct.h>
#include <errno.h>
#include <fcntl.h>
#include <io.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <windows.h>

#define O_CLOEXEC 0
#define O_DIRECTORY 0
#define O_NONBLOCK 0
#define O_NOFOLLOW 0
#define mkdir(path, mode) _mkdir(path)
#define fsync(fd) _commit(fd)
#define fchmod(fd, mode) ((void)(fd), (void)(mode), 0)
#define lstat(path, info) stat((path), (info))

#ifndef S_ISLNK
#define S_ISLNK(mode) 0
#endif
#ifndef S_ISSOCK
#define S_ISSOCK(mode) 0
#endif
#ifndef S_ISFIFO
#define S_ISFIFO(mode) (((mode) & S_IFMT) == _S_IFIFO)
#endif
#ifndef S_ISBLK
#define S_ISBLK(mode) 0
#endif

/* chmod: Windows only has the read-only bit. */
static inline int luna_chmod(const char *path, int mode) {
    return _chmod(path, (mode & 0200) ? (_S_IREAD | _S_IWRITE) : _S_IREAD);
}
#define chmod(path, mode) luna_chmod((path), (int)(mode))

/* rename replaces an existing destination (C's rename refuses on Windows). */
static inline int luna_rename(const char *from, const char *to) {
    if (MoveFileExA(from, to, MOVEFILE_REPLACE_EXISTING | MOVEFILE_COPY_ALLOWED))
        return 0;
    switch (GetLastError()) {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
        errno = ENOENT;
        break;
    case ERROR_ACCESS_DENIED:
    case ERROR_SHARING_VIOLATION:
        errno = EACCES;
        break;
    default:
        errno = EIO;
    }
    return -1;
}
#define rename luna_rename

/* A unique file made exclusively from a template ending in XXXXXX. */
static inline int luna_mkostemp(char *tmpl, int flags) {
    (void)flags;
    if (_mktemp_s(tmpl, strlen(tmpl) + 1) != 0)
        return -1;
    return _open(tmpl, _O_RDWR | _O_CREAT | _O_EXCL | _O_BINARY, _S_IREAD | _S_IWRITE);
}
#define mkostemp luna_mkostemp

static inline int luna_mkfifo(const char *path, int mode) {
    (void)path;
    (void)mode;
    errno = ENOSYS;
    return -1;
}
#define mkfifo luna_mkfifo

/* Links: symbolic ones need a privilege most programs lack and are refused; hard ones exist. */
static inline int luna_symlink(const char *target, const char *path) {
    (void)target;
    (void)path;
    errno = ENOSYS;
    return -1;
}
#define symlink luna_symlink

static inline ssize_t luna_readlink(const char *path, char *buffer, size_t size) {
    (void)path;
    (void)buffer;
    (void)size;
    errno = EINVAL;
    return -1;
}
#define readlink luna_readlink

static inline int luna_hardlink(const char *existing, const char *created) {
    if (CreateHardLinkA(created, existing, NULL))
        return 0;
    errno = GetLastError() == ERROR_ALREADY_EXISTS ? EEXIST : ENOENT;
    return -1;
}
#define link luna_hardlink

/* realpath(path, NULL): the absolute path of something that exists, with `/`. */
static inline char *luna_realpath(const char *path, char *unused) {
    (void)unused;
    if (_access(path, 0) != 0)
        return NULL;
    char *full = _fullpath(NULL, path, 0);
    if (full)
        for (char *at = full; *at; ++at)
            if (*at == '\\')
                *at = '/';
    return full;
}
#define realpath luna_realpath

#ifndef UTIME_NOW
#define UTIME_NOW ((1l << 30) - 1l)
#define UTIME_OMIT ((1l << 30) - 2l)
#endif

static inline FILETIME luna_filetime(const struct timespec *at) {
    FILETIME result;
    unsigned long long ticks = (unsigned long long)at->tv_sec * 10000000ull + (unsigned long long)at->tv_nsec / 100ull
        + 116444736000000000ull;
    result.dwLowDateTime = (DWORD)(ticks & 0xffffffffu);
    result.dwHighDateTime = (DWORD)(ticks >> 32);
    return result;
}

/* futimens(fd, {access, modification}) with UTIME_NOW and UTIME_OMIT, through SetFileTime. */
static inline int luna_futimens(int fd, const struct timespec times[2]) {
    HANDLE handle = (HANDLE)_get_osfhandle(fd);
    if (handle == INVALID_HANDLE_VALUE) {
        errno = EBADF;
        return -1;
    }
    FILETIME access, modified, now;
    GetSystemTimeAsFileTime(&now);
    FILETIME *access_arg = NULL, *modified_arg = NULL;
    if (!times || times[0].tv_nsec != UTIME_OMIT) {
        access = (!times || times[0].tv_nsec == UTIME_NOW) ? now : luna_filetime(&times[0]);
        access_arg = &access;
    }
    if (!times || times[1].tv_nsec != UTIME_OMIT) {
        modified = (!times || times[1].tv_nsec == UTIME_NOW) ? now : luna_filetime(&times[1]);
        modified_arg = &modified;
    }
    if (!SetFileTime(handle, NULL, access_arg, modified_arg)) {
        errno = EACCES;
        return -1;
    }
    return 0;
}
#define futimens luna_futimens

#endif
#endif
