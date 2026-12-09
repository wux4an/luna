/*
 *  ____________________________________
 * / luna/src/std/net/native.c          \
 * |                                    |
 * | @std.net core: sockets, waits, DNS |
 * | threads, addresses                 |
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

#define _GNU_SOURCE /* accept4 */

#ifdef _WIN32
/* Winsock (internals/specs/release-pipeline.md, phase 5b, stage 4). A socket is a SOCKET handle that the module keeps
 * in an int, as it keeps a descriptor elsewhere (a kernel handle's value is small: the poller already does it with
 * every other handle); the calls below are wrapped so that the body reads as the POSIX one and `errno` carries the
 * error. AF_UNIX works where Windows has it (10 and later). */
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <ws2tcpip.h>
#include <afunix.h>
#include <iphlpapi.h>
#include <windows.h>
#endif

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

#include <ctype.h>
#include <errno.h>
#include <pthread.h>
#include <stddef.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#ifndef _WIN32
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <signal.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#endif

#ifndef _WIN32
#define NET_MSG_TRUNC MSG_TRUNC
#define SET_IFINDEX(request, index) ((request).imr_ifindex = (int)(index))
#endif

#ifndef TCP_KEEPIDLE
#define TCP_KEEPIDLE TCP_KEEPALIVE /* (macOS names the idle time before the first probe so) */
#endif

#ifdef _WIN32
#ifndef TCP_KEEPIDLE
#define TCP_KEEPIDLE 3
#endif
#ifndef TCP_KEEPINTVL
#define TCP_KEEPINTVL 17
#endif
#ifndef SIO_UDP_CONNRESET
#define SIO_UDP_CONNRESET _WSAIOW(IOC_VENDOR, 12)
#endif
#ifndef EAI_SYSTEM
#define EAI_SYSTEM (-11) /* (getaddrinfo has no errno here) */
#endif
#define MSG_NOSIGNAL 0
#define NET_MSG_TRUNC 0
#define SHUT_RD SD_RECEIVE
#define SHUT_WR SD_SEND
#define SHUT_RDWR SD_BOTH
#define ip_mreqn ip_mreq
#define SET_IFINDEX(request, index) ((request).imr_interface.s_addr = htonl((unsigned)(index)))

/* Winsock's error as the errno of the same meaning: the module's codes and messages follow it. */
static int wsa_errno(int code) {
    switch (code) {
    case 0: return 0;
    case WSAEWOULDBLOCK: return EWOULDBLOCK;
    case WSAEINPROGRESS: return EINPROGRESS;
    case WSAEALREADY: return EALREADY;
    case WSAENOTSOCK: return ENOTSOCK;
    case WSAEDESTADDRREQ: return EDESTADDRREQ;
    case WSAEMSGSIZE: return EMSGSIZE;
    case WSAEPROTOTYPE: return EPROTOTYPE;
    case WSAENOPROTOOPT: return ENOPROTOOPT;
    case WSAEPROTONOSUPPORT: return EPROTONOSUPPORT;
    case WSAEOPNOTSUPP: return EOPNOTSUPP;
    case WSAEAFNOSUPPORT: return EAFNOSUPPORT;
    case WSAEADDRINUSE: return EADDRINUSE;
    case WSAEADDRNOTAVAIL: return EADDRNOTAVAIL;
    case WSAENETDOWN: return ENETDOWN;
    case WSAENETUNREACH: return ENETUNREACH;
    case WSAENETRESET: return ENETRESET;
    case WSAECONNABORTED: return ECONNABORTED;
    case WSAECONNRESET: return ECONNRESET;
    case WSAENOBUFS: return ENOBUFS;
    case WSAEISCONN: return EISCONN;
    case WSAENOTCONN: return ENOTCONN;
    case WSAESHUTDOWN: return EPIPE;
    case WSAETIMEDOUT: return ETIMEDOUT;
    case WSAECONNREFUSED: return ECONNREFUSED;
    case WSAEHOSTUNREACH: return EHOSTUNREACH;
    case WSAEACCES: return EACCES;
    case WSAEINVAL: return EINVAL;
    case WSAEFAULT: return EFAULT;
    case WSAEMFILE: return EMFILE;
    case WSAEINTR: return EINTR;
    case WSAEBADF: return EBADF;
    case WSAENAMETOOLONG: return ENAMETOOLONG;
    default: return EIO;
    }
}

/* Windows' C library has no text for the network's errors: these are the POSIX ones. */
static const char *net_strerror(int err) {
    switch (err) {
    case EWOULDBLOCK: return "Resource temporarily unavailable";
    case EINPROGRESS: return "Operation in progress";
    case ECONNREFUSED: return "Connection refused";
    case ECONNRESET: return "Connection reset by peer";
    case ECONNABORTED: return "Software caused connection abort";
    case ETIMEDOUT: return "Connection timed out";
    case EADDRINUSE: return "Address already in use";
    case EADDRNOTAVAIL: return "Cannot assign requested address";
    case ENETUNREACH: return "Network is unreachable";
    case ENETDOWN: return "Network is down";
    case EHOSTUNREACH: return "No route to host";
    case ENOTCONN: return "Transport endpoint is not connected";
    case EISCONN: return "Transport endpoint is already connected";
    case ENOTSOCK: return "Socket operation on non-socket";
    case EAFNOSUPPORT: return "Address family not supported by protocol";
    case EPROTONOSUPPORT: return "Protocol not supported";
    case EOPNOTSUPP: return "Operation not supported";
    case EMSGSIZE: return "Message too long";
    case ENOBUFS: return "No buffer space available";
    case EALREADY: return "Operation already in progress";
    case EDESTADDRREQ: return "Destination address required";
    case ENOPROTOOPT: return "Protocol not available";
    case ENETRESET: return "Network dropped connection on reset";
    default: return strerror(err);
    }
}
#define strerror net_strerror

static int wsa_result(int r) {
    if (r == SOCKET_ERROR) {
        errno = wsa_errno(WSAGetLastError());
        return -1;
    }
    return r;
}

static int w_connect(int fd, const struct sockaddr *a, socklen_t n) { return wsa_result(connect((SOCKET)fd, a, n)); }
static int w_bind(int fd, const struct sockaddr *a, socklen_t n) { return wsa_result(bind((SOCKET)fd, a, n)); }
static int w_listen(int fd, int backlog) { return wsa_result(listen((SOCKET)fd, backlog)); }
static int w_shutdown(int fd, int how) { return wsa_result(shutdown((SOCKET)fd, how)); }
static int w_getsockname(int fd, struct sockaddr *a, socklen_t *n) { return wsa_result(getsockname((SOCKET)fd, a, n)); }
static int w_getpeername(int fd, struct sockaddr *a, socklen_t *n) { return wsa_result(getpeername((SOCKET)fd, a, n)); }
static int w_setsockopt(int fd, int level, int name, const void *value, socklen_t n) {
    return wsa_result(setsockopt((SOCKET)fd, level, name, (const char *)value, n));
}
static int w_getsockopt(int fd, int level, int name, void *value, socklen_t *n) {
    int r = wsa_result(getsockopt((SOCKET)fd, level, name, (char *)value, n));
    /* (a connect's outcome is Winsock's code) */
    if (r == 0 && level == SOL_SOCKET && name == SO_ERROR && *n == sizeof(int))
        *(int *)value = wsa_errno(*(int *)value);
    return r;
}
static ssize_t w_recv(int fd, void *buffer, size_t n, int flags) {
    return wsa_result(recv((SOCKET)fd, (char *)buffer, (int)(n > 0x40000000u ? 0x40000000u : n), flags));
}
static ssize_t w_send(int fd, const void *data, size_t n, int flags) {
    return wsa_result(send((SOCKET)fd, (const char *)data, (int)(n > 0x40000000u ? 0x40000000u : n), flags));
}
static ssize_t w_sendto(int fd, const void *data, size_t n, int flags, const struct sockaddr *a, socklen_t len) {
    return wsa_result(sendto((SOCKET)fd, (const char *)data, (int)(n > 0x40000000u ? 0x40000000u : n), flags, a, len));
}
static ssize_t w_recvfrom(int fd, void *buffer, size_t n, int flags, struct sockaddr *a, socklen_t *len) {
    return wsa_result(recvfrom((SOCKET)fd, (char *)buffer, (int)(n > 0x40000000u ? 0x40000000u : n), flags, a, len));
}
static int w_close(int fd) { return closesocket((SOCKET)fd); }
#define connect w_connect
#define bind w_bind
#define listen w_listen
#define shutdown w_shutdown
#define getsockname w_getsockname
#define getpeername w_getpeername
#define setsockopt w_setsockopt
#define getsockopt w_getsockopt
#define recv w_recv
#define send w_send
#define sendto w_sendto
#define recvfrom w_recvfrom
#define close w_close

/* A socket for the module: non-blocking, not inherited by the programs luna starts. -1 with errno set. */
static int win_prepare(SOCKET s) {
    if (s == INVALID_SOCKET) {
        errno = wsa_errno(WSAGetLastError());
        return -1;
    }
    u_long on = 1;
    if (ioctlsocket(s, FIONBIO, &on) != 0) {
        errno = wsa_errno(WSAGetLastError());
        closesocket(s);
        return -1;
    }
    SetHandleInformation((HANDLE)s, HANDLE_FLAG_INHERIT, 0);
    return (int)s;
}

static int luna_os_socket(int family, int kind) {
    SOCKET s = socket(family, kind, 0);
    int fd = win_prepare(s);
    if (fd >= 0 && kind == SOCK_DGRAM && family != AF_UNIX) {
        /* (an ICMP "port unreachable" must not turn the next recvfrom of an unconnected socket into an error) */
        BOOL off = FALSE;
        DWORD returned = 0;
        WSAIoctl(s, SIO_UDP_CONNRESET, &off, sizeof off, NULL, 0, &returned, NULL, NULL);
    }
    return fd;
}

static int luna_os_accept(int fd, struct sockaddr *address, socklen_t *length) {
    return win_prepare(accept((SOCKET)fd, address, length));
}

/* WSAStartup is counted: every state that opens the module asks, and the process keeps Winsock for its life. */
static int net_startup(void) {
    WSADATA data;
    return WSAStartup(MAKEWORD(2, 2), &data) == 0;
}
#endif

/* The native core of @std.net (internals/specs/std-net.md): sockets, waits,
 * DNS threads and address conversions. The API is net.lua. */

/* Four decimal parts of one to three digits, each up to 255 and without a leading zero: the one spelling of an IPv4
 * address every system must accept (BSD's and macOS's inet_pton read "01.2.3.4" and more, Linux's refuses). */
static int strict_ipv4(const char *text) {
    int parts = 0;
    while (1) {
        int digits = 0, value = 0;
        const char *start = text;
        while (*text >= '0' && *text <= '9' && digits < 4) {
            value = value * 10 + (*text - '0');
            ++text;
            ++digits;
        }
        if (digits < 1 || digits > 3 || value > 255 || (digits > 1 && *start == '0'))
            return 0;
        ++parts;
        if (*text == '.') {
            ++text;
            continue;
        }
        return *text == '\0' && parts == 4;
    }
}

/* IPv6 text: only hex digits and colons, and an IPv4 tail (the part after the last colon, when it has a dot) in the strict
 * spelling; the rest is inet_pton's. */
static int strict_ipv6_text(const char *text) {
    for (const char *at = text; *at; ++at)
        if (!((*at >= '0' && *at <= '9') || (*at >= 'a' && *at <= 'f') || (*at >= 'A' && *at <= 'F') || *at == ':' ||
              *at == '.'))
            return 0;
    const char *tail = strrchr(text, ':');
    return !strchr(text, '.') || (tail && strict_ipv4(tail + 1));
}

/* pton(text) -> 4 or 16 bytes | nil: inet_pton, IPv4 first. */
static int c_pton(lua_State *L) {
    size_t size;
    const char *text = luaL_checklstring(L, 1, &size);
    unsigned char bytes[16];
    if (strlen(text) != size) { /* a NUL inside: inet_pton would stop there */
        lua_pushnil(L);
        return 1;
    }
    if (strict_ipv4(text) && inet_pton(AF_INET, text, bytes) == 1) {
        lua_pushlstring(L, (const char *)bytes, 4);
        return 1;
    }
    if (strict_ipv6_text(text) && inet_pton(AF_INET6, text, bytes) == 1) {
        lua_pushlstring(L, (const char *)bytes, 16);
        return 1;
    }
    lua_pushnil(L);
    return 1;
}

/* --- Waiting without @std.async ----------------------------------------------------- */

#ifdef _WIN32
/* wait({fd, "r" | "w", ...}, timeout) -> fd, mode | nil, "timeout". Sockets are asked with WSAPoll, the handles that
 * are not (a lookup's event) with a zero wait, on a 1 ms tick: Windows has no one call for both. */
static int c_wait(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    int n = (int)lua_objlen(L, 1) / 2;
    if (n < 1 || n > 64)
        return luaL_argerror(L, 1, "1 to 64 descriptors expected");
    int fds[64], writes[64];
    for (int i = 0; i < n; ++i) {
        lua_rawgeti(L, 1, 2 * i + 1);
        lua_rawgeti(L, 1, 2 * i + 2);
        fds[i] = (int)luaL_checkinteger(L, -2);
        writes[i] = strcmp(luaL_checkstring(L, -1), "w") == 0;
        lua_pop(L, 2);
    }
    double timeout = luaL_optnumber(L, 2, -1);
    LARGE_INTEGER frequency, start;
    QueryPerformanceFrequency(&frequency);
    QueryPerformanceCounter(&start);
    for (;;) {
        for (int i = 0; i < n; ++i) {
            int kind = 0;
            socklen_t len = sizeof kind;
            int ready = 0;
            if (getsockopt(fds[i], SOL_SOCKET, SO_TYPE, &kind, &len) == 0) {
                WSAPOLLFD item = {(SOCKET)fds[i], (SHORT)(writes[i] ? POLLWRNORM : POLLRDNORM), 0};
                ready = WSAPoll(&item, 1, 0) > 0 && item.revents != 0;
            } else if (writes[i]) {
                ready = 1;
            } else {
                HANDLE handle = (HANDLE)(intptr_t)fds[i];
                if (GetFileType(handle) == FILE_TYPE_PIPE) {
                    DWORD available = 0;
                    ready = !PeekNamedPipe(handle, NULL, 0, NULL, &available, NULL) || available > 0;
                } else {
                    ready = WaitForSingleObject(handle, 0) == WAIT_OBJECT_0;
                }
            }
            if (ready) {
                lua_pushinteger(L, fds[i]);
                lua_pushstring(L, writes[i] ? "w" : "r");
                return 2;
            }
        }
        LARGE_INTEGER now;
        QueryPerformanceCounter(&now);
        double spent = (double)(now.QuadPart - start.QuadPart) / (double)frequency.QuadPart;
        if (timeout >= 0 && spent >= timeout) {
            lua_pushnil(L);
            lua_pushliteral(L, "timeout");
            return 2;
        }
        Sleep(1);
    }
}
#else
/* poll() that a @std.signal signal always interrupts in the main thread:
 * one that came after the last Lua instruction but before the wait only
 * marked itself (registry["luna.signal_pending"]) and armed a hook that
 * runs at the next instruction, so poll would block over it. With every
 * signal blocked, the mark is checked; ppoll then waits with the
 * program's mask, which lets a new signal interrupt it. In a coroutine the
 * hook cannot run until the main thread does: plain poll there. */
static int wait_poll(lua_State *L, struct pollfd *fds, int n, int ms) {
    lua_getfield(L, LUA_REGISTRYINDEX, "luna.signal_pending");
    volatile sig_atomic_t *pending = lua_touserdata(L, -1);
    lua_pop(L, 1);
    int main = lua_pushthread(L);
    lua_pop(L, 1);
    if (!pending || !main)
        return poll(fds, (nfds_t)n, ms);
#if defined(__linux__)
    sigset_t all, old;
    sigfillset(&all);
    pthread_sigmask(SIG_BLOCK, &all, &old);
    if (*pending) {
        pthread_sigmask(SIG_SETMASK, &old, NULL);
        errno = EINTR;
        return -1;
    }
    struct timespec limit = {ms / 1000, (long)(ms % 1000) * 1000000};
    int ready = ppoll(fds, (nfds_t)n, ms < 0 ? NULL : &limit, &old);
    int saved = errno;
    pthread_sigmask(SIG_SETMASK, &old, NULL);
    errno = saved;
    return ready;
#else
    /* No ppoll here: wait in slices and look at the mark between them (a signal that arrives during a slice
     * interrupts it by itself). */
    int remaining = ms;
    for (;;) {
        if (*pending) {
            errno = EINTR;
            return -1;
        }
        int slice = remaining < 0 || remaining > 20 ? 20 : remaining;
        int ready = poll(fds, (nfds_t)n, slice);
        if (ready != 0)
            return ready;
        if (remaining >= 0) {
            remaining -= slice;
            if (remaining <= 0)
                return 0;
        }
    }
#endif
}

/* wait({fd, "r" | "w", ...}, timeout) -> fd, mode | nil, "timeout": poll on
 * the descriptors, at most `timeout` seconds (nil: no limit). A hang-up or
 * an error counts as ready: the next read or write reports it. */
static int c_wait(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    int n = (int)lua_objlen(L, 1) / 2;
    if (n < 1 || n > 64)
        return luaL_argerror(L, 1, "1 to 64 descriptors expected");
    struct pollfd fds[64];
    for (int i = 0; i < n; ++i) {
        lua_rawgeti(L, 1, 2 * i + 1);
        lua_rawgeti(L, 1, 2 * i + 2);
        fds[i].fd = (int)luaL_checkinteger(L, -2);
        fds[i].events = strcmp(luaL_checkstring(L, -1), "w") == 0 ? POLLOUT : POLLIN;
        fds[i].revents = 0;
        lua_pop(L, 2);
    }
    double timeout = luaL_optnumber(L, 2, -1);
    struct timespec start;
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (;;) {
        int ms = -1;
        if (timeout >= 0) {
            struct timespec now;
            clock_gettime(CLOCK_MONOTONIC, &now);
            double left = timeout - ((double)(now.tv_sec - start.tv_sec) + (double)(now.tv_nsec - start.tv_nsec) / 1e9);
            ms = left <= 0 ? 0 : left > 86400 ? 86400000 : (int)(left * 1000 + 0.999);
        }
        int ready = wait_poll(L, fds, n, ms);
        if (ready < 0 && errno == EINTR) {
            /* A signal: back to Lua, so a @std.signal handler runs (it does
             * at the next instruction); net.lua waits again for the rest. */
            lua_pushnil(L);
            lua_pushliteral(L, "interrupted");
            return 2;
        }
        if (ready < 0)
            return luna_std_fail_errno(L, "net", "poll", errno);
        if (ready == 0) {
            if (timeout >= 0) {
                struct timespec now;
                clock_gettime(CLOCK_MONOTONIC, &now);
                double spent = (double)(now.tv_sec - start.tv_sec) + (double)(now.tv_nsec - start.tv_nsec) / 1e9;
                if (spent < timeout)
                    continue; /* poll waits a day at most: more is left */
            }
            lua_pushnil(L);
            lua_pushliteral(L, "timeout");
            return 2;
        }
        for (int i = 0; i < n; ++i) {
            if (fds[i].revents) {
                lua_pushinteger(L, fds[i].fd);
                lua_pushstring(L, fds[i].events == POLLOUT ? "w" : "r");
                return 2;
            }
        }
    }
}

#endif

/* --- DNS --------------------------------------------------------------------------- */

/* A lookup runs getaddrinfo or getnameinfo on one of at most MAX_WORKERS
 * threads; its eventfd becomes readable when it is done. The thread and
 * the Lua handle each hold a reference: the last to let go frees it, so a
 * handle collected before its lookup ends leaks nothing and a lookup that
 * cannot be interrupted finishes on its own. */
#define MAX_WORKERS 16
#define MAX_QUEUED 256 /* lookups waiting for a worker: each holds an eventfd */
#define LOOKUP_TYPE "std.net.lookup"

typedef struct Lookup {
    struct Lookup *next;  /* in the queue */
    int refs;             /* __atomic */
    luna_notifier done;   /* eventfd (a pipe off Linux) */
    int reverse;
    int family;           /* AF_UNSPEC, AF_INET, AF_INET6 */
    char *host;           /* forward: the name */
    struct sockaddr_storage address; /* reverse: the address */
    socklen_t address_len;
    int status;           /* getaddrinfo's / getnameinfo's */
    int saved_errno;
    struct addrinfo *results;
    char name[NI_MAXHOST];
} Lookup;

static pthread_mutex_t queue_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t queue_ready = PTHREAD_COND_INITIALIZER;
static Lookup *queue_head, *queue_tail;
static int workers, idle_workers, queued;

static void release(Lookup *lookup) {
    if (__atomic_sub_fetch(&lookup->refs, 1, __ATOMIC_ACQ_REL) != 0)
        return;
    if (lookup->results)
        freeaddrinfo(lookup->results);
    free(lookup->host);
    luna_notifier_close(&lookup->done);
    free(lookup);
}

static void run_lookup(Lookup *lookup) {
    errno = 0;
    if (lookup->reverse) {
        lookup->status = getnameinfo((struct sockaddr *)&lookup->address, lookup->address_len, lookup->name,
                                     sizeof lookup->name, NULL, 0, NI_NAMEREQD);
    } else {
        struct addrinfo hints;
        memset(&hints, 0, sizeof hints);
        hints.ai_family = lookup->family;
        hints.ai_socktype = SOCK_STREAM; /* one entry per address */
#ifndef _WIN32
        hints.ai_flags = AI_ADDRCONFIG; /* (Windows' answers without it for a machine with only loopback too) */
#endif
        lookup->status = getaddrinfo(lookup->host, NULL, &hints, &lookup->results);
    }
    lookup->saved_errno = errno;
}

/* A worker takes lookups from the queue; it ends after 10 s without one. */
static void *worker_main(void *arg) {
    (void)arg;
    pthread_mutex_lock(&queue_lock);
    for (;;) {
        while (!queue_head) {
            struct timespec until;
            clock_gettime(CLOCK_REALTIME, &until);
            until.tv_sec += 10;
            ++idle_workers;
            int err = pthread_cond_timedwait(&queue_ready, &queue_lock, &until);
            --idle_workers;
            if (err == ETIMEDOUT && !queue_head) {
                --workers;
                pthread_mutex_unlock(&queue_lock);
                return NULL;
            }
        }
        Lookup *lookup = queue_head;
        queue_head = lookup->next;
        if (!queue_head)
            queue_tail = NULL;
        --queued;
        pthread_mutex_unlock(&queue_lock);
        /* Nobody waits for it any more (its handle was collected): skip it. */
        if (__atomic_load_n(&lookup->refs, __ATOMIC_ACQUIRE) > 1)
            run_lookup(lookup);
        luna_notifier_post(lookup->done.wfd);
        release(lookup);
        pthread_mutex_lock(&queue_lock);
    }
}

/* Queues a lookup, starting a worker if none is idle and there are fewer
 * than MAX_WORKERS. Returns 0 or an errno. Workers start with every signal
 * blocked (signals are the program's main thread's). */
static int submit(Lookup *lookup) {
    pthread_mutex_lock(&queue_lock);
    if (queued >= MAX_QUEUED) {
        pthread_mutex_unlock(&queue_lock);
        return EBUSY;
    }
    ++queued;
    lookup->next = NULL;
    if (queue_tail)
        queue_tail->next = lookup;
    else
        queue_head = lookup;
    queue_tail = lookup;
    int err = 0;
    if (idle_workers == 0 && workers < MAX_WORKERS) {
        pthread_attr_t attr;
        pthread_attr_init(&attr);
        pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
        pthread_attr_setstacksize(&attr, 256 * 1024);
#ifndef _WIN32
        sigset_t all, old;
        sigfillset(&all);
        pthread_sigmask(SIG_SETMASK, &all, &old);
#endif
        pthread_t id;
        err = pthread_create(&id, &attr, worker_main, NULL);
#ifndef _WIN32
        pthread_sigmask(SIG_SETMASK, &old, NULL);
#endif
        pthread_attr_destroy(&attr);
        if (err == 0)
            ++workers;
        else if (workers > 0)
            err = 0; /* the running workers will take it */
    }
    if (err == 0)
        pthread_cond_signal(&queue_ready);
    else {
        /* Nobody will run it: take it back. */
        Lookup **at = &queue_head;
        Lookup *previous = NULL;
        while (*at && *at != lookup) {
            previous = *at;
            at = &(*at)->next;
        }
        *at = lookup->next;
        if (queue_tail == lookup)
            queue_tail = previous;
        --queued;
    }
    pthread_mutex_unlock(&queue_lock);
    return err;
}

static Lookup **check_lookup(lua_State *L) {
    return (Lookup **)luaL_checkudata(L, 1, LOOKUP_TYPE);
}

static int lookup_gc(lua_State *L) {
    Lookup **handle = check_lookup(L);
    if (*handle) {
        release(*handle);
        *handle = NULL;
    }
    return 0;
}

/* A handle without a lookup yet: created before anything is allocated, so
 * that out of memory leaks nothing (the handle frees what it holds). */
static Lookup **push_handle(lua_State *L) {
    Lookup **handle = (Lookup **)lua_newuserdata(L, sizeof *handle);
    *handle = NULL;
    luaL_getmetatable(L, LOOKUP_TYPE);
    lua_setmetatable(L, -2);
    return handle;
}

/* A new lookup owned by the handle on top (one reference: the handle's). */
static Lookup *new_lookup(lua_State *L, Lookup **handle) {
    Lookup *lookup = calloc(1, sizeof *lookup);
    if (!lookup)
        luaL_error(L, "net: out of memory");
    lookup->done.rfd = lookup->done.wfd = -1;
    lookup->refs = 1;
    *handle = lookup;
    return lookup;
}

/* Starts the handle's lookup (filled by the caller) -> the handle. */
static int start_lookup(lua_State *L, Lookup *lookup) {
    if (luna_notifier_open(&lookup->done) != 0)
        return luna_std_fail_errno(L, "net", "eventfd", errno);
    lookup->refs = 2; /* the handle's and the worker's */
    int err = submit(lookup);
    if (err == EBUSY) {
        lookup->refs = 1;
        return luna_std_fail(L, "net", "busy", "too many lookups waiting (%d)", MAX_QUEUED);
    }
    if (err != 0) {
        lookup->refs = 1;
        return luna_std_fail_errno(L, "net", "pthread_create", err);
    }
    return 1;
}

/* resolve(host, family) -> lookup handle | nil, message, code */
static int c_resolve(lua_State *L) {
    size_t size;
    const char *host = luaL_checklstring(L, 1, &size);
    const char *family = luaL_optstring(L, 2, "any");
    Lookup **handle = push_handle(L);
    Lookup *lookup = new_lookup(L, handle);
    lookup->host = malloc(size + 1);
    if (!lookup->host)
        return luaL_error(L, "net.resolve: out of memory");
    memcpy(lookup->host, host, size + 1);
    lookup->family = strcmp(family, "ipv4") == 0 ? AF_INET : strcmp(family, "ipv6") == 0 ? AF_INET6 : AF_UNSPEC;
    return start_lookup(L, lookup);
}

/* reverse(bytes) -> lookup handle (bytes: 4 or 16, from pton) */
static int c_reverse(lua_State *L) {
    size_t size;
    const char *bytes = luaL_checklstring(L, 1, &size);
    luaL_argcheck(L, size == 4 || size == 16, 1, "4 or 16 bytes expected");
    Lookup **handle = push_handle(L);
    Lookup *lookup = new_lookup(L, handle);
    lookup->reverse = 1;
    if (size == 4) {
        struct sockaddr_in *a = (struct sockaddr_in *)&lookup->address;
        a->sin_family = AF_INET;
        memcpy(&a->sin_addr, bytes, 4);
        lookup->address_len = sizeof *a;
    } else {
        struct sockaddr_in6 *a = (struct sockaddr_in6 *)&lookup->address;
        a->sin6_family = AF_INET6;
        memcpy(&a->sin6_addr, bytes, 16);
        lookup->address_len = sizeof *a;
    }
    return start_lookup(L, lookup);
}

/* lookup:fd() -> the eventfd, readable once it is done */
static int lookup_fd(lua_State *L) {
    Lookup **handle = check_lookup(L);
    luaL_argcheck(L, *handle != NULL, 1, "the lookup is over");
    lua_pushinteger(L, (*handle)->done.rfd);
    return 1;
}

static const char *lookup_code(int status) {
    switch (status) {
    case EAI_NONAME:
#ifdef EAI_NODATA
    case EAI_NODATA:
#endif
        return "not_found";
    case EAI_AGAIN:
    case EAI_FAIL:
        return "unreachable";
    case EAI_MEMORY:
        return "memory";
    default:
        return "invalid";
    }
}

/* lookup:result() -> {address, ...} | name | nil, message, code, once its
 * eventfd was readable. Addresses are bytes (pton's form), without
 * duplicates, in the resolver's order. */
static int lookup_result(lua_State *L) {
    Lookup **handle = check_lookup(L);
    Lookup *lookup = *handle;
    luaL_argcheck(L, lookup != NULL, 1, "the lookup is over");
    if (lookup->status != 0) {
        const char *what = lookup->status == EAI_SYSTEM ? strerror(lookup->saved_errno) : gai_strerror(lookup->status);
        lua_pushnil(L);
        lua_pushstring(L, what);
        lua_pushstring(L, lookup->status == EAI_SYSTEM ? luna_std_errno_code(lookup->saved_errno)
                                                       : lookup_code(lookup->status));
        return 3;
    }
    if (lookup->reverse) {
        lua_pushstring(L, lookup->name);
        return 1;
    }
    lua_newtable(L);
    int count = 0;
    for (struct addrinfo *ai = lookup->results; ai; ai = ai->ai_next) {
        const void *bytes;
        size_t size;
        if (ai->ai_family == AF_INET) {
            bytes = &((struct sockaddr_in *)ai->ai_addr)->sin_addr;
            size = 4;
        } else if (ai->ai_family == AF_INET6) {
            bytes = &((struct sockaddr_in6 *)ai->ai_addr)->sin6_addr;
            size = 16;
        } else {
            continue;
        }
        int seen = 0;
        for (int i = 1; i <= count && !seen; ++i) {
            lua_rawgeti(L, -1, i);
            size_t other_size;
            const char *other = lua_tolstring(L, -1, &other_size);
            seen = other_size == size && memcmp(other, bytes, size) == 0;
            lua_pop(L, 1);
        }
        if (!seen) {
            lua_pushlstring(L, (const char *)bytes, size);
            lua_rawseti(L, -2, ++count);
        }
    }
    return 1;
}

/* hostname() -> this machine's name */
static int c_hostname(lua_State *L) {
    char name[256];
    if (gethostname(name, sizeof name - 1) != 0)
        return luna_std_fail_errno(L, "net.hostname", "gethostname", errno);
    name[sizeof name - 1] = '\0';
    lua_pushstring(L, name);
    return 1;
}

/* ntop(bytes) -> text (inet_ntop) */
static int c_ntop(lua_State *L) {
    size_t size;
    const char *bytes = luaL_checklstring(L, 1, &size);
    char text[INET6_ADDRSTRLEN];
    if (size != 4 && size != 16)
        return luaL_argerror(L, 1, "4 or 16 bytes expected");
    inet_ntop(size == 4 ? AF_INET : AF_INET6, bytes, text, sizeof text);
    lua_pushstring(L, text);
    return 1;
}

/* --- Sockets ----------------------------------------------------------------------- */

/* A socket owned by Lua: non-blocking and close-on-exec from its creation,
 * closed by close() or when collected. A closed socket's methods answer
 * nil, "closed". Every method that would wait answers false instead: the
 * waiting is net.lua's (async or poll). */
#define SOCKET_TYPE "std.net.socket"

typedef struct {
    int fd;
    int family;      /* AF_INET, AF_INET6, AF_UNIX */
    int pending_err; /* an error recv met after returning data: the next recv's */
    char *datagram;  /* recvfrom's buffer, kept and grown: a flood of datagrams allocates nothing */
    size_t datagram_size;
    int adopted;     /* taken over with from_fd: its number is in `adopted_fds` */
} Socket;

/* The descriptors taken over with from_fd, so one cannot get two owners
 * (two closes would close an unrelated descriptor that reused the number;
 * review). Process-wide: async.thread states share it. */
#define ADOPTED_MAX (1 << 20)
static unsigned char adopted_fds[ADOPTED_MAX / 8];
static pthread_mutex_t adopted_lock = PTHREAD_MUTEX_INITIALIZER;

static int adopt(int fd) {
    pthread_mutex_lock(&adopted_lock);
    int taken = adopted_fds[fd / 8] & (1 << (fd % 8));
    if (!taken)
        adopted_fds[fd / 8] |= (unsigned char)(1 << (fd % 8));
    pthread_mutex_unlock(&adopted_lock);
    return !taken;
}

static void unadopt(int fd) {
    pthread_mutex_lock(&adopted_lock);
    adopted_fds[fd / 8] &= (unsigned char)~(1 << (fd % 8));
    pthread_mutex_unlock(&adopted_lock);
}

/* nil, reason (strerror, first letter lowered), code. A kernel's
 * ETIMEDOUT on an open connection (retransmissions, keepalive) is a dead
 * connection, "reset": "timeout" is a wait that ran out and leaves the
 * connection usable. */
static int fail_as(lua_State *L, int err, const char *code) {
    char reason[128];
    snprintf(reason, sizeof reason, "%s", strerror(err));
    if (reason[0] && reason[1] && isupper((unsigned char)reason[0]) && !isupper((unsigned char)reason[1]))
        reason[0] = (char)tolower((unsigned char)reason[0]);
    lua_pushnil(L);
    lua_pushstring(L, reason);
    lua_pushstring(L, code ? code : luna_std_errno_code(err));
    return 3;
}

static int fail(lua_State *L, int err) {
    return fail_as(L, err, NULL);
}

static int fail_stream(lua_State *L, int err) {
    return fail_as(L, err, err == ETIMEDOUT ? "reset" : NULL);
}

static int closed(lua_State *L) {
    lua_pushnil(L);
    lua_pushliteral(L, "the socket is closed");
    lua_pushliteral(L, "closed");
    return 3;
}

static Socket *check_socket(lua_State *L) {
    return (Socket *)luaL_checkudata(L, 1, SOCKET_TYPE);
}

/* The userdata comes first, the descriptor after: out of memory can then
 * never leak a descriptor. */
static Socket *push_socket(lua_State *L, int fd, int family) {
    Socket *sock = (Socket *)lua_newuserdata(L, sizeof *sock);
    sock->fd = fd;
    sock->family = family;
    sock->pending_err = 0;
    sock->datagram = NULL;
    sock->datagram_size = 0;
    sock->adopted = 0;
    luaL_getmetatable(L, SOCKET_TYPE);
    lua_setmetatable(L, -2);
    return sock;
}

/* socket(family, kind) -> socket | nil, reason, code. family: "ipv4",
 * "ipv6", "unix"; kind: "stream", "datagram". */
static int c_socket(lua_State *L) {
    static const char *const families[] = {"ipv4", "ipv6", "unix", NULL};
    static const int family_values[] = {AF_INET, AF_INET6, AF_UNIX};
    static const char *const kinds[] = {"stream", "datagram", NULL};
    int family = family_values[luaL_checkoption(L, 1, NULL, families)];
    int kind = luaL_checkoption(L, 2, NULL, kinds) == 0 ? SOCK_STREAM : SOCK_DGRAM;
    Socket *sock = push_socket(L, -1, family);
    sock->fd = luna_os_socket(family, kind);
    if (sock->fd < 0)
        return fail(L, errno);
    return 1;
}

/* from_fd(fd) -> socket, family ("ipv4", "ipv6", "unix") | nil, message,
 * code: takes over a listening stream socket the process inherited (from
 * a supervisor, or systemd's LISTEN_FDS): it becomes non-blocking and
 * close-on-exec, and closes with the socket. */
static int c_from_fd(lua_State *L) {
    lua_Integer fd = luaL_checkinteger(L, 1);
    luaL_argcheck(L, fd >= 0 && fd < ADOPTED_MAX, 1, "a descriptor expected");
    int value = 0;
    socklen_t len = sizeof value;
    if (getsockopt((int)fd, SOL_SOCKET, SO_TYPE, &value, &len) != 0) {
        if (errno == ENOTSOCK || errno == EBADF)
            return luna_std_fail(L, "net", "invalid", "descriptor %d is not an open socket", (int)fd);
        return fail(L, errno);
    }
    if (value != SOCK_STREAM)
        return luna_std_fail(L, "net", "invalid", "descriptor %d is not a stream socket", (int)fd);
    len = sizeof value;
    if (getsockopt((int)fd, SOL_SOCKET, SO_ACCEPTCONN, &value, &len) != 0 || !value)
        return luna_std_fail(L, "net", "invalid", "descriptor %d is not listening", (int)fd);
    int family = 0;
    {
        struct sockaddr_storage name;
        socklen_t name_len = sizeof name;
        if (getsockname((int)fd, (struct sockaddr *)&name, &name_len) != 0)
            return fail(L, errno);
        family = name.ss_family;
    }
    if (family != AF_INET && family != AF_INET6 && family != AF_UNIX)
        return luna_std_fail(L, "net", "invalid", "descriptor %d is not an IP or Unix socket", (int)fd);
    if (!adopt((int)fd))
        return luna_std_fail(L, "net", "invalid", "descriptor %d was already taken over", (int)fd);
#ifdef _WIN32
    {
        u_long on = 1;
        ioctlsocket((SOCKET)fd, FIONBIO, &on);
        SetHandleInformation((HANDLE)(intptr_t)fd, HANDLE_FLAG_INHERIT, 0);
    }
#else
    fcntl((int)fd, F_SETFD, fcntl((int)fd, F_GETFD) | FD_CLOEXEC);
    fcntl((int)fd, F_SETFL, fcntl((int)fd, F_GETFL) | O_NONBLOCK);
#endif
    Socket *sock = push_socket(L, (int)fd, family);
    sock->adopted = 1;
    lua_pushstring(L, family == AF_INET ? "ipv4" : family == AF_INET6 ? "ipv6" : "unix");
    return 2;
}

/* Fills `address` from the Lua arguments at `index`: the address's bytes
 * (4 or 16) and a port, or a Unix path ("@name": the abstract namespace).
 * Returns its length, or 0 (with an error pushed by luaL_argerror). */
static socklen_t to_sockaddr(lua_State *L, Socket *sock, int index, struct sockaddr_storage *address) {
    memset(address, 0, sizeof *address);
    size_t size;
    const char *bytes = luaL_checklstring(L, index, &size);
    if (sock->family == AF_UNIX) {
        struct sockaddr_un *un = (struct sockaddr_un *)address;
        un->sun_family = AF_UNIX;
        int abstract = size > 0 && bytes[0] == '@';
        luaL_argcheck(L, size > 0 && size < sizeof un->sun_path && !memchr(bytes, '\0', size), index,
                      "a Unix socket path of 1 to 107 bytes expected");
        memcpy(un->sun_path, bytes, size);
        if (abstract) {
            un->sun_path[0] = '\0';
            return (socklen_t)(offsetof(struct sockaddr_un, sun_path) + size);
        }
        return (socklen_t)sizeof *un;
    }
    lua_Integer port = luaL_checkinteger(L, index + 1);
    luaL_argcheck(L, port >= 0 && port <= 65535, index + 1, "a port from 0 to 65535 expected");
    if (sock->family == AF_INET) {
        luaL_argcheck(L, size == 4, index, "an IPv4 address expected");
        struct sockaddr_in *in = (struct sockaddr_in *)address;
        in->sin_family = AF_INET;
        in->sin_port = htons((uint16_t)port);
        memcpy(&in->sin_addr, bytes, 4);
        return (socklen_t)sizeof *in;
    }
    luaL_argcheck(L, size == 16, index, "an IPv6 address expected");
    struct sockaddr_in6 *in6 = (struct sockaddr_in6 *)address;
    in6->sin6_family = AF_INET6;
    in6->sin6_port = htons((uint16_t)port);
    memcpy(&in6->sin6_addr, bytes, 16);
    return (socklen_t)sizeof *in6;
}

/* Pushes an address: bytes and port, or a Unix path ("@name" for the
 * abstract namespace, "" for an unnamed socket). Returns 2. */
static int push_sockaddr(lua_State *L, const struct sockaddr_storage *address, socklen_t len) {
    if (address->ss_family == AF_INET) {
        const struct sockaddr_in *in = (const struct sockaddr_in *)address;
        lua_pushlstring(L, (const char *)&in->sin_addr, 4);
        lua_pushinteger(L, ntohs(in->sin_port));
    } else if (address->ss_family == AF_INET6) {
        const struct sockaddr_in6 *in6 = (const struct sockaddr_in6 *)address;
        lua_pushlstring(L, (const char *)&in6->sin6_addr, 16);
        lua_pushinteger(L, ntohs(in6->sin6_port));
    } else if (address->ss_family == AF_UNIX) {
        const struct sockaddr_un *un = (const struct sockaddr_un *)address;
        size_t size = (size_t)len > offsetof(struct sockaddr_un, sun_path) ? (size_t)len - offsetof(struct sockaddr_un, sun_path) : 0;
#ifdef __linux__ /* (the abstract namespace is Linux's: elsewhere a leading NUL is an unnamed socket) */
        if (size > 0 && un->sun_path[0] == '\0') {
            lua_pushliteral(L, "@");
            lua_pushlstring(L, un->sun_path + 1, size - 1);
            lua_concat(L, 2);
        } else
#endif
        {
            lua_pushlstring(L, un->sun_path, strnlen(un->sun_path, size));
        }
        lua_pushnil(L);
    } else {
        lua_pushnil(L);
        lua_pushnil(L);
    }
    return 2;
}

/* sock:connect(address, port) -> true | false (in progress) | nil, reason, code */
static int sock_connect(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd < 0)
        return closed(L);
    struct sockaddr_storage address;
    socklen_t len = to_sockaddr(L, sock, 2, &address);
    while (connect(sock->fd, (struct sockaddr *)&address, len) != 0) {
        if (errno == EINTR)
            continue;
        if (errno == EINPROGRESS || errno == EWOULDBLOCK || (errno == EAGAIN && sock->family != AF_UNIX)) {
            lua_pushboolean(L, 0);
            return 1;
        }
        if (errno == EAGAIN) { /* a Unix server whose backlog is full */
            lua_pushnil(L);
            lua_pushliteral(L, "the server's backlog is full");
            lua_pushliteral(L, "busy");
            return 3;
        }
        return fail(L, errno);
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* sock:connect_result() -> true | nil, reason, code: the outcome of a
 * connect in progress, once the socket is writable. */
static int sock_connect_result(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd < 0)
        return closed(L);
    int err = 0;
    socklen_t len = sizeof err;
    if (getsockopt(sock->fd, SOL_SOCKET, SO_ERROR, &err, &len) != 0)
        return fail(L, errno);
    if (err == ECONNRESET || err == EPIPE) {
        /* It connected, and the peer reset it already (reading SO_ERROR
         * took the error): what it sent first is still to be read, then the
         * reset. */
        sock->pending_err = err;
        err = 0;
    }
    if (err != 0)
        return fail(L, err);
    lua_pushboolean(L, 1);
    return 1;
}

/* sock:bind(address, port) -> true | nil, reason, code */
static int sock_bind(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd < 0)
        return closed(L);
    struct sockaddr_storage address;
    socklen_t len = to_sockaddr(L, sock, 2, &address);
    /* sock:bind(path, nil, mask): a Unix socket file is created with the
     * umask `mask` (process-wide for the call): it never exists with
     * looser permissions than asked. */
#ifdef _WIN32
    /* (no umask: a socket file there takes its folder's rights) */
    int r = bind(sock->fd, (struct sockaddr *)&address, len);
    int err = errno;
#else
    int masked = sock->family == AF_UNIX && lua_isnumber(L, 4);
    mode_t old = 0;
    if (masked)
        old = umask((mode_t)lua_tointeger(L, 4));
    int r = bind(sock->fd, (struct sockaddr *)&address, len);
    int err = errno;
    if (masked)
        umask(old);
#endif
    if (r != 0)
        return fail(L, err);
    lua_pushboolean(L, 1);
    return 1;
}

/* sock:listen(backlog) -> true | nil, reason, code */
static int sock_listen(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd < 0)
        return closed(L);
    int backlog = (int)luaL_optinteger(L, 2, 128);
    if (listen(sock->fd, backlog < 1 ? 1 : backlog) != 0)
        return fail(L, errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* sock:accept() -> socket, address, port | false | nil, reason, code */
static int sock_accept(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd < 0)
        return closed(L);
    struct sockaddr_storage address;
    socklen_t len = sizeof address;
    Socket *accepted = push_socket(L, -1, sock->family);
    int fd;
    while ((fd = luna_os_accept(sock->fd, (struct sockaddr *)&address, &len)) < 0) {
        if (errno == EINTR)
            continue;
        /* Errors of the connection being accepted: try the next one. */
        if (errno == ECONNABORTED || errno == EPROTO)
            continue;
        if (errno == EAGAIN || errno == EWOULDBLOCK) {
            lua_pushboolean(L, 0);
            return 1;
        }
        return fail(L, errno);
    }
    accepted->fd = fd;
    push_sockaddr(L, &address, len);
    return 3;
}

/* sock:recv(n) -> data | "" (the end) | false | nil, reason, code */
static int sock_recv(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd < 0)
        return closed(L);
    lua_Integer n = luaL_checkinteger(L, 2);
    luaL_argcheck(L, n > 0 && n <= 16 * 1024 * 1024, 2, "1 byte to 16 MiB expected");
    if (sock->pending_err) {
        int err = sock->pending_err;
        sock->pending_err = 0;
        return fail_stream(L, err);
    }
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    /* Read into Lua's buffer in pieces of at most LUAL_BUFFERSIZE. */
    size_t want = (size_t)n, got = 0;
    while (got < want) {
        size_t piece = want - got < LUAL_BUFFERSIZE ? want - got : LUAL_BUFFERSIZE;
        char *at = luaL_prepbuffer(&b);
        ssize_t r = recv(sock->fd, at, piece, 0);
        if (r < 0 && errno == EINTR)
            continue;
        if (r < 0) {
            int err = errno;
            if (got > 0) {
                /* What arrived first. The kernel reports an error once
                 * (the next recv would say "the end"): keep it. */
                if (err != EAGAIN && err != EWOULDBLOCK)
                    sock->pending_err = err;
                break;
            }
            luaL_pushresult(&b);
            lua_pop(L, 1);
            if (err == EAGAIN || err == EWOULDBLOCK) {
                lua_pushboolean(L, 0);
                return 1;
            }
            return fail_stream(L, err);
        }
        luaL_addsize(&b, (size_t)r);
        got += (size_t)r;
        if (r == 0 || (size_t)r < piece)
            break; /* the end, or all that has arrived */
    }
    luaL_pushresult(&b);
    return 1;
}

/* sock:send(data, from) -> bytes sent | false | nil, reason, code: from
 * data's byte `from` (1-based), never raising SIGPIPE. */
static int sock_send(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd < 0)
        return closed(L);
    size_t size;
    const char *data = luaL_checklstring(L, 2, &size);
    lua_Integer from = luaL_optinteger(L, 3, 1);
    luaL_argcheck(L, from >= 1 && (size_t)from <= size + 1, 3, "out of range");
    ssize_t r;
    while ((r = send(sock->fd, data + from - 1, size - (size_t)(from - 1), MSG_NOSIGNAL)) < 0 && errno == EINTR) {
    }
    if (r < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK) {
            lua_pushboolean(L, 0);
            return 1;
        }
        return fail_stream(L, errno);
    }
    lua_pushinteger(L, r);
    return 1;
}

/* sock:sendto(data, address, port) -> bytes sent | false | nil, reason,
 * code: one datagram (a Unix one: address is the path, no port). */
static int sock_sendto(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd < 0)
        return closed(L);
    size_t size;
    const char *data = luaL_checklstring(L, 2, &size);
    struct sockaddr_storage address;
    socklen_t len = to_sockaddr(L, sock, 3, &address);
    ssize_t r;
    while ((r = sendto(sock->fd, data, size, MSG_NOSIGNAL, (struct sockaddr *)&address, len)) < 0 && errno == EINTR) {
    }
    if (r < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK) {
            lua_pushboolean(L, 0);
            return 1;
        }
        return fail(L, errno);
    }
    lua_pushinteger(L, r);
    return 1;
}

/* sock:recvfrom(max) -> data, address, port, truncated | false | nil,
 * reason, code: one datagram, at most `max` bytes (a longer one is cut,
 * and `truncated` says so). */
static int sock_recvfrom(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd < 0)
        return closed(L);
    lua_Integer max = luaL_checkinteger(L, 2);
    luaL_argcheck(L, max > 0 && max <= 16 * 1024 * 1024, 2, "1 byte to 16 MiB expected");
    if (sock->datagram_size < (size_t)max) {
        char *grown = realloc(sock->datagram, (size_t)max);
        if (!grown)
            return luaL_error(L, "net: out of memory");
        sock->datagram = grown;
        sock->datagram_size = (size_t)max;
    }
    char *buffer = sock->datagram;
    struct sockaddr_storage address;
    socklen_t len = sizeof address;
    memset(&address, 0, sizeof address);
    ssize_t r;
#ifdef __APPLE__
    /* (recvfrom's MSG_TRUNC does not report the full size there: recvmsg's flag says the datagram was cut) */
    {
        struct iovec chunk = {buffer, (size_t)max};
        struct msghdr message;
        memset(&message, 0, sizeof message);
        message.msg_name = &address;
        message.msg_namelen = sizeof address;
        message.msg_iov = &chunk;
        message.msg_iovlen = 1;
        while ((r = recvmsg(sock->fd, &message, 0)) < 0 && errno == EINTR) {
        }
        len = message.msg_namelen;
        if (r >= 0 && (message.msg_flags & MSG_TRUNC))
            r = (ssize_t)max + 1;
    }
#else
    while ((r = recvfrom(sock->fd, buffer, (size_t)max, NET_MSG_TRUNC, (struct sockaddr *)&address, &len)) < 0 &&
           errno == EINTR) {
    }
#endif
#ifdef _WIN32
    if (r < 0 && errno == EMSGSIZE) /* (no MSG_TRUNC: the datagram was cut to the buffer, and says so this way) */
        r = (ssize_t)max + 1;
#endif
    if (r < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK) {
            lua_pushboolean(L, 0);
            return 1;
        }
        return fail(L, errno);
    }
    lua_pushlstring(L, buffer, (size_t)r > (size_t)max ? (size_t)max : (size_t)r);
    if (sock->family == AF_UNIX && address.ss_family == 0) {
        /* From an unnamed socket: no address at all; its path is "". */
        address.ss_family = AF_UNIX;
        len = (socklen_t)offsetof(struct sockaddr_un, sun_path);
    }
    push_sockaddr(L, &address, len);
    lua_pushboolean(L, (size_t)r > (size_t)max);
    return 4;
}

/* sock:shutdown("read" | "write" | "both") -> true | nil, reason, code */
static int sock_shutdown(lua_State *L) {
    static const char *const hows[] = {"read", "write", "both", NULL};
    static const int how_values[] = {SHUT_RD, SHUT_WR, SHUT_RDWR};
    Socket *sock = check_socket(L);
    int how = how_values[luaL_checkoption(L, 2, NULL, hows)];
    if (sock->fd < 0)
        return closed(L);
    if (shutdown(sock->fd, how) != 0)
        return fail(L, errno);
    lua_pushboolean(L, 1);
    return 1;
}

static int sock_close(lua_State *L) {
    Socket *sock = check_socket(L);
    if (sock->fd >= 0) {
        if (sock->adopted)
            unadopt(sock->fd);
        close(sock->fd);
        sock->fd = -1;
    }
    free(sock->datagram);
    sock->datagram = NULL;
    sock->datagram_size = 0;
    return 0;
}

static int sock_fd(lua_State *L) {
    lua_pushinteger(L, check_socket(L)->fd);
    return 1;
}

/* A whole number of seconds from `lowest` to a day, or an argument error. */
static int seconds_of(lua_State *L, int index, int lowest) {
    lua_Number n = lua_tonumber(L, index);
    luaL_argcheck(L, n == (lua_Number)(int)n && n >= lowest && n <= 86400, index,
                  "whole seconds up to a day expected");
    return (int)n;
}

/* sock:set(name, value) -> true | nil, reason, code. Names: nodelay,
 * keepalive (seconds; false: off), linger (seconds; false: off),
 * reuse_address, reuse_port, v6_only, broadcast. */
static int sock_set(lua_State *L) {
    static const char *const names[] = {"nodelay", "keepalive", "linger", "reuse_address", "reuse_port",
                                        "v6_only", "broadcast", "multicast_ttl", "multicast_loop",
                                        "multicast_interface", NULL};
    Socket *sock = check_socket(L);
    int name = luaL_checkoption(L, 2, NULL, names);
    if (sock->fd < 0)
        return closed(L);
    int on = lua_toboolean(L, 3);
    int r = 0;
    switch (name) {
    case 0:
        r = setsockopt(sock->fd, IPPROTO_TCP, TCP_NODELAY, &on, sizeof on);
        break;
    case 1: {
        int seconds = on && lua_isnumber(L, 3) ? seconds_of(L, 3, 1) : 0;
        r = setsockopt(sock->fd, SOL_SOCKET, SO_KEEPALIVE, &on, sizeof on);
        if (r == 0 && seconds > 0) {
            r = setsockopt(sock->fd, IPPROTO_TCP, TCP_KEEPIDLE, &seconds, sizeof seconds);
            if (r == 0)
                r = setsockopt(sock->fd, IPPROTO_TCP, TCP_KEEPINTVL, &seconds, sizeof seconds);
        }
        break;
    }
    case 2: {
        struct linger linger = {on, on && lua_isnumber(L, 3) ? seconds_of(L, 3, 0) : 0};
        r = setsockopt(sock->fd, SOL_SOCKET, SO_LINGER, &linger, sizeof linger);
        break;
    }
    case 3:
#ifdef _WIN32
        /* (Windows' SO_REUSEADDR lets another program take the port; a listener there never waits for TIME_WAIT) */
        r = 0;
#else
        r = setsockopt(sock->fd, SOL_SOCKET, SO_REUSEADDR, &on, sizeof on);
#endif
        break;
    case 4:
#ifdef _WIN32
        errno = EOPNOTSUPP;
        r = -1;
#else
        r = setsockopt(sock->fd, SOL_SOCKET, SO_REUSEPORT, &on, sizeof on);
#endif
        break;
    case 5:
        r = setsockopt(sock->fd, IPPROTO_IPV6, IPV6_V6ONLY, &on, sizeof on);
        break;
    case 6:
        r = setsockopt(sock->fd, SOL_SOCKET, SO_BROADCAST, &on, sizeof on);
        break;
    case 7: {
        lua_Integer hops = luaL_checkinteger(L, 3);
        luaL_argcheck(L, hops >= 0 && hops <= 255, 3, "0 to 255 hops expected");
        int value = (int)hops;
        r = sock->family == AF_INET6 ? setsockopt(sock->fd, IPPROTO_IPV6, IPV6_MULTICAST_HOPS, &value, sizeof value)
                                     : setsockopt(sock->fd, IPPROTO_IP, IP_MULTICAST_TTL, &value, sizeof value);
        if (r == 0 && sock->family == AF_INET6) /* dual stack: IPv4 datagrams follow the IPv4 option */
            setsockopt(sock->fd, IPPROTO_IP, IP_MULTICAST_TTL, &value, sizeof value);
        break;
    }
    case 8:
        r = sock->family == AF_INET6 ? setsockopt(sock->fd, IPPROTO_IPV6, IPV6_MULTICAST_LOOP, &on, sizeof on)
                                     : setsockopt(sock->fd, IPPROTO_IP, IP_MULTICAST_LOOP, &on, sizeof on);
        if (r == 0 && sock->family == AF_INET6)
            setsockopt(sock->fd, IPPROTO_IP, IP_MULTICAST_LOOP, &on, sizeof on);
        break;
    case 9: {
        unsigned index = if_nametoindex(luaL_checkstring(L, 3));
        if (index == 0)
            return fail(L, errno ? errno : ENODEV);
        struct ip_mreqn request;
        memset(&request, 0, sizeof request);
        SET_IFINDEX(request, index);
        if (sock->family == AF_INET6) {
            int value = (int)index;
            r = setsockopt(sock->fd, IPPROTO_IPV6, IPV6_MULTICAST_IF, &value, sizeof value);
            if (r == 0)
                setsockopt(sock->fd, IPPROTO_IP, IP_MULTICAST_IF, &request, sizeof request);
        } else {
            r = setsockopt(sock->fd, IPPROTO_IP, IP_MULTICAST_IF, &request, sizeof request);
        }
        break;
    }
    }
    if (r != 0)
        return fail(L, errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* sock:membership(group, interface, join) -> true | nil, reason, code:
 * joins (or leaves) a multicast group (bytes) on an interface (a name, or
 * nil: the system's choice). An IPv4 group on an IPv6 socket is joined as
 * IPv4 (dual stack). */
static int sock_membership(lua_State *L) {
    Socket *sock = check_socket(L);
    size_t size;
    const char *group = luaL_checklstring(L, 2, &size);
    const char *name = luaL_optstring(L, 3, NULL);
    int join = lua_toboolean(L, 4);
    luaL_argcheck(L, size == 4 || size == 16, 2, "a group address expected");
    if (sock->fd < 0)
        return closed(L);
    unsigned index = 0;
    if (name && (index = if_nametoindex(name)) == 0)
        return fail(L, errno ? errno : ENODEV);
    int r;
    if (size == 4) {
        struct ip_mreqn request;
        memset(&request, 0, sizeof request);
        memcpy(&request.imr_multiaddr, group, 4);
        SET_IFINDEX(request, index);
        r = setsockopt(sock->fd, IPPROTO_IP, join ? IP_ADD_MEMBERSHIP : IP_DROP_MEMBERSHIP, &request, sizeof request);
    } else {
        struct ipv6_mreq request;
        memset(&request, 0, sizeof request);
        memcpy(&request.ipv6mr_multiaddr, group, 16);
        request.ipv6mr_interface = index;
        r = setsockopt(sock->fd, IPPROTO_IPV6, join ? IPV6_JOIN_GROUP : IPV6_LEAVE_GROUP, &request, sizeof request);
    }
    if (r != 0)
        return fail(L, errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* sock:address("local" | "remote") -> address, port | nil, reason, code */
static int sock_address(lua_State *L) {
    Socket *sock = check_socket(L);
    int remote = strcmp(luaL_checkstring(L, 2), "remote") == 0;
    if (sock->fd < 0)
        return closed(L);
    struct sockaddr_storage address;
    socklen_t len = sizeof address;
    memset(&address, 0, sizeof address);
    int r = remote ? getpeername(sock->fd, (struct sockaddr *)&address, &len)
                   : getsockname(sock->fd, (struct sockaddr *)&address, &len);
    if (r != 0)
        return fail(L, errno);
    return push_sockaddr(L, &address, len);
}

static void register_socket_type(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"connect", sock_connect},   {"connect_result", sock_connect_result},
        {"bind", sock_bind},         {"listen", sock_listen},
        {"accept", sock_accept},     {"recv", sock_recv},
        {"send", sock_send},         {"shutdown", sock_shutdown},
        {"close", sock_close},       {"fd", sock_fd},
        {"set", sock_set},           {"address", sock_address},
        {"sendto", sock_sendto},     {"recvfrom", sock_recvfrom},
        {"membership", sock_membership},
        {NULL, NULL},
    };
    luaL_newmetatable(L, SOCKET_TYPE);
    lua_pushcfunction(L, sock_close);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);
}

/* The identity of what is at a path (lstat: device and inode; on Windows the volume and the file's index, the
 * socket file being a reparse point of AF_UNIX) as text; 0 when nothing is there. */
#ifdef _WIN32
static wchar_t *wide_path(const char *path) {
    int needed = MultiByteToWideChar(CP_UTF8, 0, path, -1, NULL, 0);
    if (needed <= 0)
        return NULL;
    wchar_t *wide = (wchar_t *)malloc(sizeof(wchar_t) * (size_t)needed);
    if (wide)
        MultiByteToWideChar(CP_UTF8, 0, path, -1, wide, needed);
    return wide;
}

static int identity_of(const char *path, char *out, size_t size, int *is_socket) {
    wchar_t *wide = wide_path(path);
    if (!wide)
        return 0;
    HANDLE h = CreateFileW(wide, FILE_READ_ATTRIBUTES, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
                           OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    if (h == INVALID_HANDLE_VALUE) {
        free(wide);
        return 0;
    }
    BY_HANDLE_FILE_INFORMATION info;
    int ok = GetFileInformationByHandle(h, &info);
    CloseHandle(h);
    if (!ok) {
        free(wide);
        return 0;
    }
    /* (the reparse tag is in the find data: IO_REPARSE_TAG_AF_UNIX) */
    WIN32_FIND_DATAW found;
    HANDLE f = FindFirstFileW(wide, &found);
    *is_socket = 0;
    if (f != INVALID_HANDLE_VALUE) {
        *is_socket = (found.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) && found.dwReserved0 == 0x80000023u;
        FindClose(f);
    }
    free(wide);
    snprintf(out, size, "%lu:%lu%08lu", (unsigned long)info.dwVolumeSerialNumber, (unsigned long)info.nFileIndexHigh,
             (unsigned long)info.nFileIndexLow);
    return 1;
}
#else
static int identity_of(const char *path, char *out, size_t size, int *is_socket) {
    struct stat info;
    if (lstat(path, &info) != 0)
        return 0;
    snprintf(out, size, "%llu:%llu", (unsigned long long)info.st_dev, (unsigned long long)info.st_ino);
    *is_socket = S_ISSOCK(info.st_mode);
    return 1;
}
#endif

/* file_type(path) -> "socket" | "other", identity | nil (nothing there) */
static int c_file_type(lua_State *L) {
    char id[64];
    int is_socket;
    if (!identity_of(luaL_checkstring(L, 1), id, sizeof id, &is_socket)) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushstring(L, is_socket ? "socket" : "other");
    lua_pushstring(L, id);
    return 2;
}

/* unlink_socket(path, identity) -> whether it removed it: only the socket
 * file of that identity (the one bound), never anything else that took its
 * place. */
static int c_unlink_socket(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *expected = luaL_checkstring(L, 2);
    char id[64];
    int is_socket;
    int same = identity_of(path, id, sizeof id, &is_socket) && is_socket && strcmp(id, expected) == 0;
#ifdef _WIN32
    wchar_t *wide = same ? wide_path(path) : NULL;
    lua_pushboolean(L, wide && DeleteFileW(wide));
    free(wide);
#else
    lua_pushboolean(L, same && unlink(path) == 0);
#endif
    return 1;
}

/* chmod_socket(path, identity, mode) -> true | nil, reason, code: only the
 * socket file of that identity (a symlink put in its place is refused). */
static int c_chmod_socket(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *expected = luaL_checkstring(L, 2);
    lua_Integer mode = luaL_checkinteger(L, 3);
    luaL_argcheck(L, mode >= 0 && mode <= 07777, 3, "permission bits expected");
    char id[64];
    int is_socket;
    if (!identity_of(path, id, sizeof id, &is_socket) || !is_socket || strcmp(id, expected) != 0)
        return fail(L, EEXIST);
#ifndef _WIN32 /* (a socket file on Windows has the rights of its folder) */
    if (chmod(path, (mode_t)mode) != 0)
        return fail(L, errno);
#endif
    lua_pushboolean(L, 1);
    return 1;
}

/* getcwd() -> the current directory | nil, reason, code */
static int c_getcwd(lua_State *L) {
#ifdef _WIN32
    wchar_t wide[32768];
    DWORD n = GetCurrentDirectoryW((DWORD)(sizeof wide / sizeof wide[0]), wide);
    char path[4096];
    int bytes = n ? WideCharToMultiByte(CP_UTF8, 0, wide, (int)n, path, (int)sizeof path - 1, NULL, NULL) : 0;
    if (bytes <= 0)
        return fail(L, ENAMETOOLONG);
    path[bytes] = '\0';
    for (char *at = path; *at; ++at)
        if (*at == '\\')
            *at = '/';
    lua_pushstring(L, path);
    return 1;
#else
    char path[4096];
    if (!getcwd(path, sizeof path))
        return fail(L, errno);
    lua_pushstring(L, path);
    return 1;
#endif
}

#ifndef _WIN32
/* The number of leading one bits of a netmask. */
static int prefix_of(const unsigned char *mask, size_t size) {
    int bits = 0;
    for (size_t i = 0; i < size; ++i) {
        for (int b = 7; b >= 0 && (mask[i] >> b) & 1; --b)
            ++bits;
        if (mask[i] != 0xff)
            break;
    }
    return bits;
}
#endif

#ifdef _WIN32
/* interfaces() on Windows: GetAdaptersAddresses; the name is the one if_nametoindex takes back. */
static int c_interfaces(lua_State *L) {
    ULONG size = 32768;
    IP_ADAPTER_ADDRESSES *list = NULL;
    ULONG status = ERROR_BUFFER_OVERFLOW;
    for (int tries = 0; tries < 4 && status == ERROR_BUFFER_OVERFLOW; ++tries) {
        free(list);
        list = (IP_ADAPTER_ADDRESSES *)malloc(size);
        if (!list)
            return luaL_error(L, "net.interfaces: out of memory");
        status = GetAdaptersAddresses(AF_UNSPEC, GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER,
                                      NULL, list, &size);
    }
    if (status != NO_ERROR) {
        free(list);
        return fail(L, EIO);
    }
    lua_newtable(L);
    int count = 0;
    for (IP_ADAPTER_ADDRESSES *a = list; a; a = a->Next) {
        char name[IF_NAMESIZE + 1];
        if (!if_indextoname(a->IfIndex ? a->IfIndex : a->Ipv6IfIndex, name))
            snprintf(name, sizeof name, "%lu", (unsigned long)a->IfIndex);
        lua_createtable(L, 0, 4);
        lua_pushstring(L, name);
        lua_setfield(L, -2, "name");
        lua_pushboolean(L, a->OperStatus == IfOperStatusUp);
        lua_setfield(L, -2, "up");
        lua_pushboolean(L, a->IfType == IF_TYPE_SOFTWARE_LOOPBACK);
        lua_setfield(L, -2, "loopback");
        lua_newtable(L);
        int n = 0;
        for (IP_ADAPTER_UNICAST_ADDRESS *u = a->FirstUnicastAddress; u; u = u->Next) {
            const struct sockaddr *sa = u->Address.lpSockaddr;
            if (!sa || (sa->sa_family != AF_INET && sa->sa_family != AF_INET6))
                continue;
            lua_createtable(L, 2, 0);
            if (sa->sa_family == AF_INET)
                lua_pushlstring(L, (const char *)&((const struct sockaddr_in *)sa)->sin_addr, 4);
            else
                lua_pushlstring(L, (const char *)&((const struct sockaddr_in6 *)sa)->sin6_addr, 16);
            lua_rawseti(L, -2, 1);
            lua_pushinteger(L, u->OnLinkPrefixLength);
            lua_rawseti(L, -2, 2);
            lua_rawseti(L, -2, ++n);
        }
        lua_setfield(L, -2, "addresses");
        lua_rawseti(L, -2, ++count);
    }
    free(list);
    return 1;
}
#else
/* interfaces() -> {{name, up, loopback, addresses = {{bytes, prefix}, ...}}, ...}
 * | nil, reason, code (getifaddrs; one entry per interface, in its order). */
#define IFADDRS_TYPE "std.net.ifaddrs"

static int ifaddrs_gc(lua_State *L) {
    struct ifaddrs **list = (struct ifaddrs **)luaL_checkudata(L, 1, IFADDRS_TYPE);
    if (*list) {
        freeifaddrs(*list);
        *list = NULL;
    }
    return 0;
}

static int c_interfaces(lua_State *L) {
    /* The list is held by a userdata that frees it when collected: a Lua
     * allocation that fails below cannot leak it. */
    struct ifaddrs **guard = (struct ifaddrs **)lua_newuserdata(L, sizeof *guard);
    *guard = NULL;
    luaL_getmetatable(L, IFADDRS_TYPE);
    lua_setmetatable(L, -2);
    struct ifaddrs *list;
    if (getifaddrs(&list) != 0)
        return fail(L, errno);
    *guard = list;
    lua_newtable(L);
    int count = 0;
    for (struct ifaddrs *ifa = list; ifa; ifa = ifa->ifa_next) {
        /* The interface's entry: found by name, or a new one. */
        int at = 0;
        for (int i = 1; i <= count && !at; ++i) {
            lua_rawgeti(L, -1, i);
            lua_getfield(L, -1, "name");
            if (strcmp(lua_tostring(L, -1), ifa->ifa_name) == 0)
                at = i;
            lua_pop(L, 2);
        }
        if (!at) {
            at = ++count;
            lua_createtable(L, 0, 4);
            lua_pushstring(L, ifa->ifa_name);
            lua_setfield(L, -2, "name");
            lua_pushboolean(L, (ifa->ifa_flags & IFF_UP) != 0);
            lua_setfield(L, -2, "up");
            lua_pushboolean(L, (ifa->ifa_flags & IFF_LOOPBACK) != 0);
            lua_setfield(L, -2, "loopback");
            lua_newtable(L);
            lua_setfield(L, -2, "addresses");
            lua_rawseti(L, -2, at);
        }
        if (!ifa->ifa_addr || (ifa->ifa_addr->sa_family != AF_INET && ifa->ifa_addr->sa_family != AF_INET6))
            continue;
        const void *bytes, *mask = NULL;
        size_t size;
        if (ifa->ifa_addr->sa_family == AF_INET) {
            bytes = &((struct sockaddr_in *)ifa->ifa_addr)->sin_addr;
            if (ifa->ifa_netmask)
                mask = &((struct sockaddr_in *)ifa->ifa_netmask)->sin_addr;
            size = 4;
        } else {
            bytes = &((struct sockaddr_in6 *)ifa->ifa_addr)->sin6_addr;
            if (ifa->ifa_netmask)
                mask = &((struct sockaddr_in6 *)ifa->ifa_netmask)->sin6_addr;
            size = 16;
        }
        lua_rawgeti(L, -1, at);
        lua_getfield(L, -1, "addresses");
        lua_createtable(L, 2, 0);
        lua_pushlstring(L, (const char *)bytes, size);
        lua_rawseti(L, -2, 1);
        lua_pushinteger(L, mask ? prefix_of((const unsigned char *)mask, size) : (int)size * 8);
        lua_rawseti(L, -2, 2);
        lua_rawseti(L, -2, (int)lua_objlen(L, -2) + 1);
        lua_pop(L, 2);
    }
    freeifaddrs(list);
    *guard = NULL;
    return 1;
}

#endif

/* now() -> seconds of the monotonic clock */
static int c_now(lua_State *L) {
#ifdef _WIN32
    LARGE_INTEGER frequency, now;
    QueryPerformanceFrequency(&frequency);
    QueryPerformanceCounter(&now);
    lua_pushnumber(L, (lua_Number)now.QuadPart / (lua_Number)frequency.QuadPart);
#else
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    lua_pushnumber(L, (lua_Number)ts.tv_sec + (lua_Number)ts.tv_nsec / 1e9);
#endif
    return 1;
}

int luaopen_std_net_native(lua_State *L) {
#ifdef _WIN32
    if (!net_startup())
        return luaL_error(L, "@std.net: Winsock did not start");
#endif
    static const luaL_Reg lookup_methods[] = {
        {"fd", lookup_fd},
        {"result", lookup_result},
        {NULL, NULL},
    };
    luaL_newmetatable(L, LOOKUP_TYPE);
    lua_pushcfunction(L, lookup_gc);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, lookup_methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);
    register_socket_type(L);
#ifndef _WIN32
    luaL_newmetatable(L, IFADDRS_TYPE);
    lua_pushcfunction(L, ifaddrs_gc);
    lua_setfield(L, -2, "__gc");
    lua_pop(L, 1);
#endif

    static const luaL_Reg functions[] = {
        {"pton", c_pton},
        {"ntop", c_ntop},
        {"wait", c_wait},
        {"resolve", c_resolve},
        {"reverse", c_reverse},
        {"hostname", c_hostname},
        {"socket", c_socket},
        {"from_fd", c_from_fd},
        {"now", c_now},
        {"file_type", c_file_type},
        {"unlink_socket", c_unlink_socket},
        {"chmod_socket", c_chmod_socket},
        {"getcwd", c_getcwd},
        {"interfaces", c_interfaces},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
