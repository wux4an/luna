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
