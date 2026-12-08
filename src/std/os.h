/*
 *  ______________________________________
 * / luna/src/std/os.h                    \
 * |                                      |
 * | What the @std natives ask of the     |
 * | system that differs by platform      |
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

#ifndef LUNA_STD_OS_H
#define LUNA_STD_OS_H

/* The platform layer the native modules of @std share (internals/specs/release-pipeline.md, phase 3b): Linux is the
 * reference; macOS and Windows (mingw-w64) get what each module needs to compile and keep its meaning. Header-only
 * and static, like errors.h: a binary that links several modules has no duplicate symbol. */

#include <errno.h>
#include <stddef.h>
#include <string.h>

#if defined(_WIN32)
#include <windows.h>
/* advapi32's RtlGenRandom, under the name it is exported with (always linked: kernel32 and advapi32 are in every link). */
BOOLEAN NTAPI SystemFunction036(PVOID buffer, ULONG length);
#elif defined(__APPLE__)
#include <sys/random.h>
#include <unistd.h>
#else
#include <sys/random.h>
#endif

#if !defined(_WIN32)
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <sys/socket.h>
#include <unistd.h>
#if defined(__linux__)
#include <sched.h>
#include <sys/eventfd.h>
#elif defined(__APPLE__)
#include <mach-o/dyld.h>
#endif

/* A wake-up that a thread (or a signal's hook) posts and an event loop waits on: an eventfd on Linux, a non-blocking
 * pipe elsewhere (kqueue has no eventfd). `rfd` is what the loop watches for readability and drains; `wfd` is what a
 * poster writes (the same descriptor on Linux). */
typedef struct {
    int rfd;
    int wfd;
} luna_notifier;

/* Opens a notifier: 0, or -1 with errno set. Both ends are non-blocking and close-on-exec. */
static inline int luna_notifier_open(luna_notifier *n) {
#if defined(__linux__)
    int fd = eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC);
    if (fd < 0)
        return -1;
    n->rfd = n->wfd = fd;
    return 0;
#else
    int fds[2];
    if (pipe(fds) != 0)
        return -1;
    for (int i = 0; i < 2; ++i) {
        if (fcntl(fds[i], F_SETFD, FD_CLOEXEC) != 0 || fcntl(fds[i], F_SETFL, O_NONBLOCK) != 0) {
            int saved = errno;
            close(fds[0]);
            close(fds[1]);
            errno = saved;
            return -1;
        }
    }
    n->rfd = fds[0];
    n->wfd = fds[1];
    return 0;
#endif
}

/* Posts a wake-up through the write end (a full pipe already holds one: nothing is lost). */
static inline void luna_notifier_post(int wfd) {
#if defined(__linux__)
    uint64_t one = 1;
    while (write(wfd, &one, sizeof one) < 0 && errno == EINTR) {
    }
#else
    char one = 1;
    while (write(wfd, &one, 1) < 0 && errno == EINTR) {
    }
#endif
}

/* Empties the read end. */
static inline void luna_notifier_drain(int rfd) {
#if defined(__linux__)
    uint64_t count;
    while (read(rfd, &count, sizeof count) < 0 && errno == EINTR) {
    }
#else
    char buffer[256];
    ssize_t n;
    while ((n = read(rfd, buffer, sizeof buffer)) < 0 && errno == EINTR) {
    }
    /* (a pipe holds as many bytes as were posted: read until it would block) */
    while (n == (ssize_t)sizeof buffer && (n = read(rfd, buffer, sizeof buffer)) > 0) {
    }
#endif
}

static inline void luna_notifier_close(luna_notifier *n) {
    if (n->rfd >= 0)
        close(n->rfd);
    if (n->wfd >= 0 && n->wfd != n->rfd)
        close(n->wfd);
    n->rfd = n->wfd = -1;
}

#if !defined(MSG_NOSIGNAL)
/* (macOS has no per-call flag: SO_NOSIGPIPE is set on each socket instead) */
#define MSG_NOSIGNAL 0
#endif

/* A non-blocking, close-on-exec socket (SOCK_NONBLOCK and SOCK_CLOEXEC are Linux's: elsewhere the flags are set after
 * the fact, and SIGPIPE is turned into EPIPE with SO_NOSIGPIPE). -1 with errno set. */
static inline int luna_os_prepare_socket(int fd) {
    if (fd < 0)
        return fd;
    int saved = 0;
    if (fcntl(fd, F_SETFD, FD_CLOEXEC) != 0 || fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) != 0)
        saved = errno ? errno : EIO;
#if defined(SO_NOSIGPIPE)
    if (!saved) {
        int on = 1;
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
    }
#endif
    if (saved) {
        close(fd);
        errno = saved;
        return -1;
    }
    return fd;
}

static inline int luna_os_socket(int family, int kind) {
#if defined(SOCK_NONBLOCK) && defined(SOCK_CLOEXEC)
    return socket(family, kind | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
#else
    return luna_os_prepare_socket(socket(family, kind, 0));
#endif
}

static inline int luna_os_accept(int fd, struct sockaddr *address, socklen_t *length) {
#if defined(SOCK_NONBLOCK) && defined(SOCK_CLOEXEC) && defined(__linux__)
    return accept4(fd, address, length, SOCK_NONBLOCK | SOCK_CLOEXEC);
#else
    return luna_os_prepare_socket(accept(fd, address, length));
#endif
}

/* The running executable's path (absolute, links resolved) in `path` (PATH_MAX bytes): 0, or -1 with errno set. */
static inline int luna_os_executable(char *path, size_t size) {
#if defined(__APPLE__)
    char raw[PATH_MAX];
    uint32_t length = sizeof(raw);
    if (_NSGetExecutablePath(raw, &length) != 0) {
        errno = ENAMETOOLONG;
        return -1;
    }
    char resolved[PATH_MAX];
    if (!realpath(raw, resolved))
        return -1;
    if (strlen(resolved) >= size) {
        errno = ENAMETOOLONG;
        return -1;
    }
    strcpy(path, resolved);
    return 0;
#else
    ssize_t n = readlink("/proc/self/exe", path, size - 1);
    if (n < 0)
        return -1;
    path[n] = '\0';
    return 0;
#endif
}

/* The processors this process may run on: its affinity on Linux (a container or taskset limits it), the online ones
 * elsewhere (macOS has no affinity); at least 1. */
static inline int luna_os_cpus(void) {
#if defined(__linux__) && defined(CPU_COUNT)
    cpu_set_t set;
    if (sched_getaffinity(0, sizeof set, &set) == 0) {
        int count = CPU_COUNT(&set);
        if (count > 0)
            return count;
    }
#endif
    long online = sysconf(_SC_NPROCESSORS_ONLN);
    return online > 0 ? (int)online : 1;
}
#endif

#if defined(_WIN32)
#include <stdint.h>
#include <stdio.h>

/* A wake-up that a thread posts and an event loop waits on: a manual-reset event (a waitable handle, which the
 * @std.async poller waits on). `rfd` and `wfd` are the handle's value (the poller calls descriptors what it
 * watches: on Windows they are handles). */
typedef struct {
    int rfd;
    int wfd;
} luna_notifier;

static inline int luna_notifier_open(luna_notifier *n) {
    HANDLE event = CreateEventA(NULL, TRUE, FALSE, NULL);
    if (!event) {
        errno = ENOMEM;
        return -1;
    }
    n->rfd = n->wfd = (int)(intptr_t)event;
    return 0;
}

static inline void luna_notifier_post(int wfd) {
    SetEvent((HANDLE)(intptr_t)wfd);
}

static inline void luna_notifier_drain(int rfd) {
    ResetEvent((HANDLE)(intptr_t)rfd);
}

static inline void luna_notifier_close(luna_notifier *n) {
    if (n->rfd > 0)
        CloseHandle((HANDLE)(intptr_t)n->rfd);
    n->rfd = n->wfd = -1;
}

/* The running executable's path, absolute, with `/` (UTF-8, whatever the code page): 0, or -1 with errno set. */
static inline int luna_os_executable(char *path, size_t size) {
    wchar_t wide[32768];
    DWORD n = GetModuleFileNameW(NULL, wide, (DWORD)(sizeof wide / sizeof wide[0]));
    if (n == 0 || n >= sizeof wide / sizeof wide[0]) {
        errno = ENAMETOOLONG;
        return -1;
    }
    int bytes = WideCharToMultiByte(CP_UTF8, 0, wide, (int)n, path, (int)size - 1, NULL, NULL);
    if (bytes <= 0) {
        errno = ENAMETOOLONG;
        return -1;
    }
    path[bytes] = '\0';
    for (char *at = path; *at; ++at)
        if (*at == '\\')
            *at = '/';
    return 0;
}

/* The processors this process may run on (its affinity mask), at least 1. */
static inline int luna_os_cpus(void) {
    DWORD_PTR process, system;
    if (GetProcessAffinityMask(GetCurrentProcess(), &process, &system) && process) {
        int count = 0;
        for (; process; process &= process - 1)
            ++count;
        return count;
    }
    SYSTEM_INFO info;
    GetSystemInfo(&info);
    return info.dwNumberOfProcessors > 0 ? (int)info.dwNumberOfProcessors : 1;
}
#endif

/* Fills `buffer` with `n` bytes of the system's cryptographic generator: 0, or -1 with errno set. */
static inline int luna_os_random(void *buffer, size_t n) {
    unsigned char *p = (unsigned char *)buffer;
    while (n) {
#if defined(_WIN32)
        ULONG chunk = n > 0x10000000u ? 0x10000000u : (ULONG)n;
        if (!SystemFunction036(p, chunk)) {
            errno = EIO;
            return -1;
        }
        p += chunk;
        n -= chunk;
#elif defined(__APPLE__)
        /* getentropy gives at most 256 bytes at a time. */
        size_t chunk = n > 256 ? 256 : n;
        if (getentropy(p, chunk) != 0) {
            if (errno == EINTR)
                continue;
            return -1;
        }
        p += chunk;
        n -= chunk;
#else
        ssize_t got = getrandom(p, n, 0);
        if (got < 0) {
            if (errno == EINTR)
                continue;
            return -1;
        }
        p += got;
        n -= (size_t)got;
#endif
    }
    return 0;
}

#endif
