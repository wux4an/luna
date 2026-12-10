/*
 *  ______________________________________
 * / luna/src/std/winfs.h                 \
 * |                                      |
 * | The file calls of @std.fs on         |
 * | Windows: UTF-8 names through the     |
 * | wide API, POSIX's answers            |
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

#ifndef LUNA_STD_WINFS_H
#define LUNA_STD_WINFS_H

/* Included last by a module whose files must behave on Windows as they do on Linux (internals/specs/release-pipeline.md,
 * phase 5b, stage 5). The C library's narrow functions depend on the process's code page and on a manifest; these take
 * the names as UTF-8 and call the wide Win32 API, so any name works, long ones included (`\\?\`). They also answer as
 * POSIX does: `ENOTDIR` for a file in the middle of a path, `EISDIR` for a directory opened as a file, 64-bit sizes and
 * times with the 100 ns ticks of NTFS, files opened so that they can be removed or renamed while open (FILE_SHARE_DELETE).
 * Header-only and static, like winposix.h. */
#ifdef _WIN32

#include "std/winposix.h"

#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <time.h>
#include <wchar.h>

/* Is an ancestor of the path a file? (then the path is not "missing": a file is in the way) */
static inline int luna_winfs_blocked_by_file(const wchar_t *wide) {
    wchar_t *copy = _wcsdup(wide);
    int blocked = 0;
    if (!copy)
        return 0;
    for (size_t i = wcslen(copy); i-- > 0;) {
        if (copy[i] != L'\\')
            continue;
        copy[i] = L'\0';
        DWORD attributes = GetFileAttributesW(copy);
        if (attributes != INVALID_FILE_ATTRIBUTES) {
            blocked = !(attributes & FILE_ATTRIBUTE_DIRECTORY);
            break;
        }
    }
    free(copy);
    return blocked;
}

/* The errno of a Win32 error. `wide` (optional) is the path that failed. */
static inline int luna_winfs_errno(DWORD error, const wchar_t *wide) {
    switch (error) {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
    case ERROR_INVALID_NAME:
    case ERROR_BAD_PATHNAME:
    case ERROR_BAD_NETPATH:
    case ERROR_BAD_NET_NAME:
    case ERROR_INVALID_DRIVE:
        return wide && luna_winfs_blocked_by_file(wide) ? ENOTDIR : ENOENT;
    case ERROR_DIRECTORY:
        return ENOTDIR;
    case ERROR_ACCESS_DENIED:
    case ERROR_PRIVILEGE_NOT_HELD:
        return EACCES;
    case ERROR_SHARING_VIOLATION:
    case ERROR_LOCK_VIOLATION:
        return EBUSY;
    case ERROR_ALREADY_EXISTS:
    case ERROR_FILE_EXISTS:
        return EEXIST;
    case ERROR_DIR_NOT_EMPTY:
        return ENOTEMPTY;
    case ERROR_DISK_FULL:
    case ERROR_HANDLE_DISK_FULL:
        return ENOSPC;
    case ERROR_NOT_SAME_DEVICE:
        return EXDEV;
    case ERROR_FILENAME_EXCED_RANGE:
        return ENAMETOOLONG;
    case ERROR_WRITE_PROTECT:
        return EROFS;
    case ERROR_INVALID_PARAMETER:
    case ERROR_INVALID_HANDLE:
        return EINVAL;
    case ERROR_NOT_ENOUGH_MEMORY:
    case ERROR_OUTOFMEMORY:
        return ENOMEM;
    case ERROR_CANT_RESOLVE_FILENAME:
        return ELOOP;
    default:
        return EIO;
    }
}

/* A UTF-8 path as a wide one (malloc'd; free it), with `\` for the separator. A path of 240 characters or more becomes
 * an absolute `\\?\` one, which Windows reads without its MAX_PATH limit. NULL with errno set when it is not UTF-8. */
static inline wchar_t *luna_widen(const char *path) {
    if (strcmp(path, "/dev/null") == 0)
        path = "NUL"; /* (the null device, by the name Windows gives it) */
    int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, NULL, 0);
    if (count <= 0) {
        errno = EINVAL;
        return NULL;
    }
    wchar_t *wide = (wchar_t *)malloc(((size_t)count + 8) * sizeof(wchar_t));
    if (!wide) {
        errno = ENOMEM;
        return NULL;
    }
    MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, wide, count);
    int verbatim = wide[0] == L'\\' && wide[1] == L'\\' && wide[2] == L'?' && wide[3] == L'\\';
    if (!verbatim)
        for (wchar_t *at = wide; *at; ++at)
            if (*at == L'/')
                *at = L'\\';
    if (!verbatim && count - 1 >= 240) {
        DWORD need = GetFullPathNameW(wide, 0, NULL, NULL);
        wchar_t *full = need ? (wchar_t *)malloc(((size_t)need + 1) * sizeof(wchar_t)) : NULL;
        if (full) {
            DWORD got = GetFullPathNameW(wide, need, full, NULL);
            size_t length = wcslen(full);
            wchar_t *out = got && got < need ? (wchar_t *)malloc((length + 16) * sizeof(wchar_t)) : NULL;
            if (out) {
                if (full[0] == L'\\' && full[1] == L'\\') { /* \\server\share -> \\?\UNC\server\share */
                    wcscpy(out, L"\\\\?\\UNC\\");
                    wcscpy(out + 8, full + 2);
                } else {
                    wcscpy(out, L"\\\\?\\");
                    wcscpy(out + 4, full);
                }
                free(full);
                free(wide);
                return out;
            }
            free(full);
        }
    }
    return wide;
}

#define LUNA_WINFS_SHARE (FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE)

/* ---- stat ---------------------------------------------------------------------------------------------------- */

/* What fs needs of a stat, with the times in nanoseconds and 64-bit sizes. `struct stat` and `stat()` are this and
 * luna_stat() in the files that include this header. */
struct luna_stat {
    uint64_t st_dev;
    uint64_t st_ino;
    unsigned int st_mode;
    unsigned int st_nlink;
    unsigned int st_uid;
    unsigned int st_gid;
    int64_t st_size;
    struct timespec st_atim;
    struct timespec st_mtim;
    struct timespec st_ctim;
};

static inline struct timespec luna_winfs_timespec(FILETIME file_time) {
    int64_t ticks =
        (int64_t)(((uint64_t)file_time.dwHighDateTime << 32) | file_time.dwLowDateTime) - 116444736000000000LL;
    int64_t seconds = ticks / 10000000;
    int64_t rest = ticks % 10000000;
    if (rest < 0) {
        rest += 10000000;
        seconds -= 1;
    }
    struct timespec result;
    result.tv_sec = (time_t)seconds;
    result.tv_nsec = (long)(rest * 100);
    return result;
}

/* The stat of an open handle: 0, or -1 with errno set. */
static inline int luna_winfs_stat_handle(HANDLE handle, struct luna_stat *info) {
    memset(info, 0, sizeof *info);
    DWORD type = GetFileType(handle);
    if (type == FILE_TYPE_CHAR) {
        info->st_mode = _S_IFCHR | 0666;
        info->st_nlink = 1;
        return 0;
    }
    if (type == FILE_TYPE_PIPE) {
        info->st_mode = _S_IFIFO | 0600;
        info->st_nlink = 1;
        return 0;
    }
    BY_HANDLE_FILE_INFORMATION found;
    if (!GetFileInformationByHandle(handle, &found)) {
        errno = luna_winfs_errno(GetLastError(), NULL);
        return -1;
    }
    int readonly = (found.dwFileAttributes & FILE_ATTRIBUTE_READONLY) != 0;
    if (found.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)
        info->st_mode = _S_IFDIR | (readonly ? 0555 : 0777);
    else
        info->st_mode = _S_IFREG | (readonly ? 0444 : 0666);
    info->st_size = (int64_t)(((uint64_t)found.nFileSizeHigh << 32) | found.nFileSizeLow);
    /* (an empty file with the system attribute is what fs.mkfifo leaves for a named pipe: fifo_windows.c) */
    if (!(found.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) && (found.dwFileAttributes & FILE_ATTRIBUTE_SYSTEM) &&
        info->st_size == 0)
        info->st_mode = _S_IFIFO | 0600;
    info->st_atim = luna_winfs_timespec(found.ftLastAccessTime);
    info->st_mtim = luna_winfs_timespec(found.ftLastWriteTime);
    info->st_ctim = luna_winfs_timespec(found.ftCreationTime);
    /* (the file index and the volume: what tells two names for one file) */
    info->st_ino = (((uint64_t)found.nFileIndexHigh << 32) | found.nFileIndexLow) & 0x1FFFFFFFFFFFFFULL;
    info->st_dev = found.dwVolumeSerialNumber;
    info->st_nlink = found.nNumberOfLinks;
    return 0;
}

static inline int luna_stat(const char *path, struct luna_stat *info) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return -1;
    HANDLE handle = CreateFileW(wide, FILE_READ_ATTRIBUTES, LUNA_WINFS_SHARE, NULL, OPEN_EXISTING,
                                FILE_FLAG_BACKUP_SEMANTICS, NULL);
    if (handle == INVALID_HANDLE_VALUE && GetLastError() == ERROR_CANT_ACCESS_FILE) /* (an AF_UNIX socket's file) */
        handle = CreateFileW(wide, FILE_READ_ATTRIBUTES, LUNA_WINFS_SHARE, NULL, OPEN_EXISTING,
                             FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    if (handle == INVALID_HANDLE_VALUE) {
        errno = luna_winfs_errno(GetLastError(), wide);
        free(wide);
        return -1;
    }
    free(wide);
    int result = luna_winfs_stat_handle(handle, info);
    int saved = errno;
    CloseHandle(handle);
    errno = saved;
    return result;
}

static inline int luna_fstat(int fd, struct luna_stat *info) {
    HANDLE handle = (HANDLE)_get_osfhandle(fd);
    if (handle == INVALID_HANDLE_VALUE) {
        errno = EBADF;
        return -1;
    }
    return luna_winfs_stat_handle(handle, info);
}

#undef lstat
#define stat luna_stat
#define fstat luna_fstat
#define lstat(path, info) luna_stat((path), (info))

/* ---- open, create, remove, rename --------------------------------------------------------------------------- */

static inline int luna_open(const char *path, int flags, ...) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return -1;
    int access_mode = flags & 3;
    DWORD access = access_mode == 0 ? GENERIC_READ : access_mode == 1 ? GENERIC_WRITE : GENERIC_READ | GENERIC_WRITE;
    DWORD disposition;
    if ((flags & O_CREAT) && (flags & O_EXCL))
        disposition = CREATE_NEW;
    else if ((flags & O_CREAT) && (flags & O_TRUNC))
        disposition = CREATE_ALWAYS;
    else if (flags & O_CREAT)
        disposition = OPEN_ALWAYS;
    else if (flags & O_TRUNC)
        disposition = TRUNCATE_EXISTING;
    else
        disposition = OPEN_EXISTING;
    HANDLE handle = CreateFileW(wide, access, LUNA_WINFS_SHARE, NULL, disposition, FILE_ATTRIBUTE_NORMAL, NULL);
    if (handle == INVALID_HANDLE_VALUE) {
        DWORD error = GetLastError();
        int err = luna_winfs_errno(error, wide);
        if (error == ERROR_ACCESS_DENIED) {
            DWORD attributes = GetFileAttributesW(wide);
            if (attributes != INVALID_FILE_ATTRIBUTES && (attributes & FILE_ATTRIBUTE_DIRECTORY))
                err = EISDIR;
        }
        free(wide);
        errno = err;
        return -1;
    }
    free(wide);
    int fd = _open_osfhandle((intptr_t)handle, (flags & O_APPEND) | (access_mode == 0 ? _O_RDONLY : 0));
    if (fd < 0) {
        CloseHandle(handle);
        errno = EMFILE;
    }
    return fd;
}
#define open luna_open

BOOLEAN NTAPI SystemFunction036(PVOID buffer, ULONG length); /* RtlGenRandom (os.h declares it too) */

/* mkostemp: a file made exclusively from a template that ends in XXXXXX (mode 0600, as POSIX's). */
static inline int luna_wmkostemp(char *tmpl, int flags) {
    (void)flags;
    size_t length = strlen(tmpl);
    if (length < 6 || strcmp(tmpl + length - 6, "XXXXXX") != 0) {
        errno = EINVAL;
        return -1;
    }
    static const char alphabet[] = "abcdefghijklmnopqrstuvwxyz0123456789";
    for (int attempt = 0; attempt < 100; ++attempt) {
        unsigned char random[6];
        if (!SystemFunction036(random, sizeof random)) {
            errno = EIO;
            return -1;
        }
        for (int i = 0; i < 6; ++i)
            tmpl[length - 6 + i] = alphabet[random[i] % (sizeof alphabet - 1)];
        int fd = luna_open(tmpl, O_RDWR | O_CREAT | O_EXCL, 0600);
        if (fd >= 0 || errno != EEXIST)
            return fd;
    }
    errno = EEXIST;
    return -1;
}
#undef mkostemp
#define mkostemp luna_wmkostemp

static inline int luna_wmkdir(const char *path) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return -1;
    BOOL ok = CreateDirectoryW(wide, NULL);
    errno = ok ? 0 : luna_winfs_errno(GetLastError(), wide);
    free(wide);
    return ok ? 0 : -1;
}
#undef mkdir
#define mkdir(path, mode) luna_wmkdir(path)

static inline int luna_wrmdir(const char *path) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return -1;
    BOOL ok = RemoveDirectoryW(wide);
    errno = ok ? 0 : luna_winfs_errno(GetLastError(), wide);
    free(wide);
    return ok ? 0 : -1;
}
#define rmdir luna_wrmdir

static inline int luna_wunlink(const char *path) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return -1;
    BOOL ok = DeleteFileW(wide);
    errno = ok ? 0 : luna_winfs_errno(GetLastError(), wide);
    free(wide);
    return ok ? 0 : -1;
}
#define unlink luna_wunlink

/* Replaces an existing destination (a read-only file too: POSIX only looks at the directory that holds it). */
static inline int luna_wrename(const char *from, const char *to) {
    wchar_t *source = luna_widen(from);
    wchar_t *target = source ? luna_widen(to) : NULL;
    if (!source || !target) {
        free(source);
        return -1;
    }
    DWORD flags = MOVEFILE_REPLACE_EXISTING | MOVEFILE_COPY_ALLOWED;
    BOOL ok = MoveFileExW(source, target, flags);
    if (!ok && GetLastError() == ERROR_ACCESS_DENIED) {
        DWORD attributes = GetFileAttributesW(target);
        if (attributes != INVALID_FILE_ATTRIBUTES && (attributes & FILE_ATTRIBUTE_READONLY) &&
            !(attributes & FILE_ATTRIBUTE_DIRECTORY)) {
            SetFileAttributesW(target, attributes & ~(DWORD)FILE_ATTRIBUTE_READONLY);
            ok = MoveFileExW(source, target, flags);
        }
    }
    errno = ok ? 0 : luna_winfs_errno(GetLastError(), source);
    free(source);
    free(target);
    return ok ? 0 : -1;
}
#undef rename
#define rename luna_wrename

/* chmod: the read-only bit is all Windows has of a mode. */
static inline int luna_wchmod(const char *path, int mode) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return -1;
    DWORD attributes = GetFileAttributesW(wide);
    BOOL ok = attributes != INVALID_FILE_ATTRIBUTES;
    if (ok) {
        DWORD wanted =
            (mode & 0200) ? attributes & ~(DWORD)FILE_ATTRIBUTE_READONLY : attributes | FILE_ATTRIBUTE_READONLY;
        ok = wanted == attributes || SetFileAttributesW(wide, wanted);
    }
    errno = ok ? 0 : luna_winfs_errno(GetLastError(), wide);
    free(wide);
    return ok ? 0 : -1;
}
#undef chmod
#define chmod(path, mode) luna_wchmod((path), (int)(mode))

static inline int luna_whardlink(const char *existing, const char *created) {
    wchar_t *from = luna_widen(existing);
    wchar_t *to = from ? luna_widen(created) : NULL;
    if (!from || !to) {
        free(from);
        return -1;
    }
    BOOL ok = CreateHardLinkW(to, from, NULL);
    errno = ok ? 0 : luna_winfs_errno(GetLastError(), to);
    free(from);
    free(to);
    return ok ? 0 : -1;
}
#undef link
#define link luna_whardlink

/* Sets the times of a path (a file, a read-only file or a directory) through a handle that asks only to write
 * attributes. UTIME_NOW is now, UTIME_OMIT leaves one alone. */
static inline int luna_utimens_path(const char *path, const struct timespec times[2]) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return -1;
    HANDLE handle = CreateFileW(wide, FILE_WRITE_ATTRIBUTES, LUNA_WINFS_SHARE, NULL, OPEN_EXISTING,
                                FILE_FLAG_BACKUP_SEMANTICS, NULL);
    if (handle == INVALID_HANDLE_VALUE) {
        errno = luna_winfs_errno(GetLastError(), wide);
        free(wide);
        return -1;
    }
    FILETIME now, access, modified;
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
    BOOL ok = SetFileTime(handle, NULL, access_arg, modified_arg);
    errno = ok ? 0 : luna_winfs_errno(GetLastError(), wide);
    CloseHandle(handle);
    free(wide);
    return ok ? 0 : -1;
}

/* ---- directories ------------------------------------------------------------------------------------------- */

struct luna_dirent {
    char d_name[1024];
};

typedef struct {
    HANDLE handle;
    WIN32_FIND_DATAW found;
    int pending; /* `found` holds an entry not yet given */
    struct luna_dirent entry;
} luna_DIR;

static inline luna_DIR *luna_opendir(const char *path) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return NULL;
    DWORD attributes = GetFileAttributesW(wide);
    if (attributes != INVALID_FILE_ATTRIBUTES && !(attributes & FILE_ATTRIBUTE_DIRECTORY)) {
        free(wide);
        errno = ENOTDIR;
        return NULL;
    }
    size_t length = wcslen(wide);
    wchar_t *pattern = (wchar_t *)malloc((length + 4) * sizeof(wchar_t));
    luna_DIR *dir = (luna_DIR *)calloc(1, sizeof *dir);
    if (!pattern || !dir) {
        free(pattern);
        free(dir);
        free(wide);
        errno = ENOMEM;
        return NULL;
    }
    wmemcpy(pattern, wide, length);
    if (length && pattern[length - 1] != L'\\')
        pattern[length++] = L'\\';
    pattern[length++] = L'*';
    pattern[length] = L'\0';
    dir->handle = FindFirstFileExW(pattern, FindExInfoBasic, &dir->found, FindExSearchNameMatch, NULL,
                                   FIND_FIRST_EX_LARGE_FETCH);
    free(pattern);
    if (dir->handle == INVALID_HANDLE_VALUE) {
        errno = luna_winfs_errno(GetLastError(), wide);
        free(wide);
        free(dir);
        return NULL;
    }
    free(wide);
    dir->pending = 1;
    return dir;
}

static inline struct luna_dirent *luna_readdir(luna_DIR *dir) {
    if (!dir->pending) {
        if (!FindNextFileW(dir->handle, &dir->found)) {
            errno = GetLastError() == ERROR_NO_MORE_FILES ? 0 : EIO;
            return NULL;
        }
    }
    dir->pending = 0;
    int size = WideCharToMultiByte(CP_UTF8, 0, dir->found.cFileName, -1, dir->entry.d_name,
                                   (int)sizeof dir->entry.d_name, NULL, NULL);
    if (size <= 0) {
        errno = EIO;
        return NULL;
    }
    return &dir->entry;
}

static inline int luna_closedir(luna_DIR *dir) {
    FindClose(dir->handle);
    free(dir);
    return 0;
}

#define DIR luna_DIR
#define dirent luna_dirent
#define opendir luna_opendir
#define readdir luna_readdir
#define closedir luna_closedir

/* ---- paths --------------------------------------------------------------------------------------------------- */

/* The path of an existing file as Windows names it: long names (`RUNNER~1` is `runneradmin`), the case on disk,
 * links resolved, `/` for the separator. NULL with errno set when it does not exist. */
static inline char *luna_wrealpath(const char *path, char *unused) {
    (void)unused;
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return NULL;
    HANDLE handle = CreateFileW(wide, 0, LUNA_WINFS_SHARE, NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
    if (handle == INVALID_HANDLE_VALUE) {
        errno = luna_winfs_errno(GetLastError(), wide);
        free(wide);
        return NULL;
    }
    free(wide);
    wchar_t *final = (wchar_t *)malloc(32768 * sizeof(wchar_t));
    if (!final) {
        CloseHandle(handle);
        errno = ENOMEM;
        return NULL;
    }
    DWORD got = GetFinalPathNameByHandleW(handle, final, 32768, VOLUME_NAME_DOS);
    CloseHandle(handle);
    if (got == 0 || got >= 32768) {
        free(final);
        errno = EIO;
        return NULL;
    }
    const wchar_t *name = final;
    if (wcsncmp(name, L"\\\\?\\UNC\\", 8) == 0) {
        final[6] = L'\\'; /* \\?\UNC\server\share -> \\server\share */
        name = final + 6;
    } else if (wcsncmp(name, L"\\\\?\\", 4) == 0) {
        name = final + 4;
    }
    int size = WideCharToMultiByte(CP_UTF8, 0, name, -1, NULL, 0, NULL, NULL);
    char *out = size > 0 ? (char *)malloc((size_t)size) : NULL;
    if (!out) {
        free(final);
        errno = ENOMEM;
        return NULL;
    }
    WideCharToMultiByte(CP_UTF8, 0, name, -1, out, size, NULL, NULL);
    free(final);
    for (char *at = out; *at; ++at)
        if (*at == '\\')
            *at = '/';
    return out;
}
#undef realpath
#define realpath luna_wrealpath

/* The working directory (malloc'd), UTF-8 with `/`. */
static inline char *luna_wgetcwd(char *unused, size_t unused_size) {
    (void)unused;
    (void)unused_size;
    DWORD need = GetCurrentDirectoryW(0, NULL);
    wchar_t *wide = need ? (wchar_t *)malloc(((size_t)need + 1) * sizeof(wchar_t)) : NULL;
    if (!wide || !GetCurrentDirectoryW(need + 1, wide)) {
        free(wide);
        errno = EIO;
        return NULL;
    }
    int size = WideCharToMultiByte(CP_UTF8, 0, wide, -1, NULL, 0, NULL, NULL);
    char *out = size > 0 ? (char *)malloc((size_t)size) : NULL;
    if (out) {
        WideCharToMultiByte(CP_UTF8, 0, wide, -1, out, size, NULL, NULL);
        for (char *at = out; *at; ++at)
            if (*at == '\\')
                *at = '/';
    } else {
        errno = ENOMEM;
    }
    free(wide);
    /* (as a POSIX getcwd does: the directory as it is on disk, long names and links resolved, not as it was spelled
     * to chdir: `RUNNER~1` is `runneradmin`) */
    char *canonical = out ? luna_wrealpath(out, NULL) : NULL;
    if (canonical) {
        free(out);
        out = canonical;
    }
    return out;
}
#undef getcwd
#define getcwd luna_wgetcwd

static inline int luna_wchdir(const char *path) {
    wchar_t *wide = luna_widen(path);
    if (!wide)
        return -1;
    DWORD attributes = GetFileAttributesW(wide);
    if (attributes != INVALID_FILE_ATTRIBUTES && !(attributes & FILE_ATTRIBUTE_DIRECTORY)) {
        free(wide);
        errno = ENOTDIR;
        return -1;
    }
    BOOL ok = SetCurrentDirectoryW(wide);
    errno = ok ? 0 : luna_winfs_errno(GetLastError(), wide);
    free(wide);
    return ok ? 0 : -1;
}
#undef chdir
#define chdir luna_wchdir

#endif
#endif
