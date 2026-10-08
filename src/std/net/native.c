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

#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

#include <arpa/inet.h>
#include <errno.h>
#include <netdb.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/eventfd.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

/* The native core of @std.net (docs/specs/std-net.md): sockets, waits,
 * DNS threads and address conversions. The API is net.lua. */

/* pton(text) -> 4 or 16 bytes | nil: inet_pton, IPv4 first. */
static int c_pton(lua_State *L) {
    const char *text = luaL_checkstring(L, 1);
    unsigned char bytes[16];
    if (inet_pton(AF_INET, text, bytes) == 1) {
        lua_pushlstring(L, (const char *)bytes, 4);
        return 1;
    }
    if (inet_pton(AF_INET6, text, bytes) == 1) {
        lua_pushlstring(L, (const char *)bytes, 16);
        return 1;
    }
    lua_pushnil(L);
    return 1;
}

/* --- Waiting without @std.async ----------------------------------------------------- */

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
        int ready = poll(fds, (nfds_t)n, ms);
        if (ready < 0 && errno == EINTR)
            continue; /* a signal: its handler ran; wait for the rest */
        if (ready < 0)
            return luna_std_fail_errno(L, "net", "poll", errno);
        if (ready == 0) {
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

/* --- DNS --------------------------------------------------------------------------- */

/* A lookup runs getaddrinfo or getnameinfo on one of at most MAX_WORKERS
 * threads; its eventfd becomes readable when it is done. The thread and
 * the Lua handle each hold a reference: the last to let go frees it, so a
 * handle collected before its lookup ends leaks nothing and a lookup that
 * cannot be interrupted finishes on its own. */
#define MAX_WORKERS 16
#define LOOKUP_TYPE "std.net.lookup"

typedef struct Lookup {
    struct Lookup *next;  /* in the queue */
    int refs;             /* __atomic */
    int fd;               /* eventfd */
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
static int workers, idle_workers;

static void release(Lookup *lookup) {
    if (__atomic_sub_fetch(&lookup->refs, 1, __ATOMIC_ACQ_REL) != 0)
        return;
    if (lookup->results)
        freeaddrinfo(lookup->results);
    free(lookup->host);
    if (lookup->fd >= 0)
        close(lookup->fd);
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
        hints.ai_flags = AI_ADDRCONFIG;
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
        pthread_mutex_unlock(&queue_lock);
        run_lookup(lookup);
        uint64_t one = 1;
        while (write(lookup->fd, &one, sizeof one) < 0 && errno == EINTR) {
        }
        release(lookup);
        pthread_mutex_lock(&queue_lock);
    }
}

/* Queues a lookup, starting a worker if none is idle and there are fewer
 * than MAX_WORKERS. Returns 0 or an errno. Workers start with every signal
 * blocked (signals are the program's main thread's). */
static int submit(Lookup *lookup) {
    pthread_mutex_lock(&queue_lock);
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
        sigset_t all, old;
        sigfillset(&all);
        pthread_sigmask(SIG_SETMASK, &all, &old);
        pthread_t id;
        err = pthread_create(&id, &attr, worker_main, NULL);
        pthread_sigmask(SIG_SETMASK, &old, NULL);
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

/* Starts a lookup (the new Lookup, filled by the caller) -> its handle. */
static int start_lookup(lua_State *L, Lookup *lookup) {
    Lookup **handle = (Lookup **)lua_newuserdata(L, sizeof *handle);
    *handle = NULL;
    luaL_getmetatable(L, LOOKUP_TYPE);
    lua_setmetatable(L, -2);
    lookup->fd = eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC);
    if (lookup->fd < 0) {
        int err = errno;
        free(lookup->host);
        free(lookup);
        return luna_std_fail_errno(L, "net", "eventfd", err);
    }
    lookup->refs = 2;
    *handle = lookup;
    int err = submit(lookup);
    if (err != 0) {
        lookup->refs = 1; /* only the handle's: collected later */
        return luna_std_fail_errno(L, "net", "pthread_create", err);
    }
    return 1;
}

/* resolve(host, family) -> lookup handle | nil, message, code */
static int c_resolve(lua_State *L) {
    size_t size;
    const char *host = luaL_checklstring(L, 1, &size);
    const char *family = luaL_optstring(L, 2, "any");
    Lookup *lookup = calloc(1, sizeof *lookup);
    if (!lookup || !(lookup->host = malloc(size + 1))) {
        free(lookup);
        return luaL_error(L, "net.resolve: out of memory");
    }
    memcpy(lookup->host, host, size + 1);
    lookup->family = strcmp(family, "ipv4") == 0 ? AF_INET : strcmp(family, "ipv6") == 0 ? AF_INET6 : AF_UNSPEC;
    return start_lookup(L, lookup);
}

/* reverse(bytes) -> lookup handle (bytes: 4 or 16, from pton) */
static int c_reverse(lua_State *L) {
    size_t size;
    const char *bytes = luaL_checklstring(L, 1, &size);
    luaL_argcheck(L, size == 4 || size == 16, 1, "4 or 16 bytes expected");
    Lookup *lookup = calloc(1, sizeof *lookup);
    if (!lookup)
        return luaL_error(L, "net.reverse: out of memory");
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
    lua_pushinteger(L, (*handle)->fd);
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
        lua_pushstring(L, lookup_code(lookup->status));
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

int luaopen_std_net_native(lua_State *L) {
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

    static const luaL_Reg functions[] = {
        {"pton", c_pton},
        {"ntop", c_ntop},
        {"wait", c_wait},
        {"resolve", c_resolve},
        {"reverse", c_reverse},
        {"hostname", c_hostname},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
