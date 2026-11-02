/*
 *  ____________________________________
 * / luna/src/std/async/thread.c        \
 * |                                    |
 * | async.thread's core: threads, Lua  |
 * | states of their own, values copied |
 * | between them                       |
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

#include "thread.h"

#include "std/errors.h"

#include "lauxlib.h"
#include "lua.h"

#include <errno.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/eventfd.h>
#include <unistd.h>

/* async.thread's core (internals/specs/std-async.md): a function runs on a
 * pthread in a Lua state of its own, made by luna's runtime as the
 * program's state is (registry["luna.new_state"]). Values cross between
 * the states by copy, done by the thread that owns both states at that
 * moment: the caller before the pthread starts, and after it ended. An
 * eventfd tells the caller's event loop that the thread ended. */

#define THREAD_TYPE "std.async.thread"
#define MAX_DEPTH 200
#define STACK_SIZE (8 * 1024 * 1024) /* as a main thread's: musl's default is 128 KiB */
#define CANCEL_EVERY 1000            /* instructions between two looks at the cancel flag */
#define SELF "std.async.thread.self" /* the thread's state's registry: its Thread */
#define START "std.async.thread.start" /* {function, arguments...} until it runs */

/* runtime.h's struct luna_state_factory (not included: @std depends only
 * on Lua). */
struct state_factory {
    lua_State *(*make)(lua_State *from);
};

typedef struct {
    lua_State *L;         /* the thread's state; NULL once closed */
    pthread_t id;
    int started, joined;
    int done_fd;          /* eventfd, written when the function returned */
    int nargs;
    int ok;               /* the function's outcome (after join) */
    int nresults;
    int cancelled;        /* read and written with __atomic builtins */
} Thread;

/* --- Copying values between states ------------------------------------------- */

/* Copies the value at `index` of `from` onto `to`. `seen` (an index of `to`)
 * maps the tables copied so far (light userdata of `from`'s table -> `to`'s
 * copy), so shared tables and cycles stay so. Returns NULL, or the name of
 * the type that cannot be copied (nothing pushed then). */
static const char *copy_value(lua_State *from, int index, lua_State *to, int seen, int depth) {
    if (!lua_checkstack(from, 4) || !lua_checkstack(to, 4))
        return "value too large";
    index = index < 0 ? lua_gettop(from) + index + 1 : index;
    switch (lua_type(from, index)) {
    case LUA_TNIL:
        lua_pushnil(to);
        return NULL;
    case LUA_TBOOLEAN:
        lua_pushboolean(to, lua_toboolean(from, index));
        return NULL;
    case LUA_TNUMBER:
        lua_pushnumber(to, lua_tonumber(from, index));
        return NULL;
    case LUA_TSTRING: {
        size_t size;
        const char *bytes = lua_tolstring(from, index, &size);
        lua_pushlstring(to, bytes, size);
        return NULL;
    }
    case LUA_TTABLE:
        break;
    default:
        return lua_typename(from, lua_type(from, index));
    }
    if (depth > MAX_DEPTH)
        return "table nested too deep";
    const void *key = lua_topointer(from, index);
    lua_pushlightuserdata(to, (void *)key);
    lua_rawget(to, seen);
    if (!lua_isnil(to, -1))
        return NULL;
    lua_pop(to, 1);
    lua_newtable(to);
    lua_pushlightuserdata(to, (void *)key);
    lua_pushvalue(to, -2);
    lua_rawset(to, seen);
    lua_pushnil(from);
    while (lua_next(from, index) != 0) {
        const char *bad = copy_value(from, -2, to, seen, depth + 1);
        if (!bad) {
            bad = copy_value(from, -1, to, seen, depth + 1);
            if (bad)
                lua_pop(to, 1); /* the key */
        }
        if (bad) {
            lua_pop(from, 2);
            lua_pop(to, 1); /* the table */
            return bad;
        }
        lua_rawset(to, -3);
        lua_pop(from, 1);
    }
    return NULL;
}

/* Copies `count` values from the top of `from` onto `to`. On failure,
 * nothing is left on `to` and the bad type is returned. */
static const char *copy_values(lua_State *from, int count, lua_State *to) {
    int first = lua_gettop(from) - count + 1;
    lua_newtable(to);
    int seen = lua_gettop(to);
    for (int i = 0; i < count; ++i) {
        const char *bad = copy_value(from, first + i, to, seen, 0);
        if (bad) {
            lua_settop(to, seen - 1);
            return bad;
        }
    }
    lua_remove(to, seen);
    return NULL;
}

/* --- The thread ------------------------------------------------------------------- */

/* The thread's error handler: the error value stays as it is (a table
 * stays a table); the traceback of any error is kept in the registry for
 * the report. */
static int thread_traceback(lua_State *L) {
    lua_getglobal(L, "debug");
    lua_getfield(L, -1, "traceback");
    lua_pushstring(L, lua_isstring(L, 1) ? lua_tostring(L, 1) : luaL_typename(L, 1));
    lua_pushinteger(L, 2);
    lua_call(L, 2, 1);
    lua_setfield(L, LUA_REGISTRYINDEX, "std.async.thread.trace");
    lua_settop(L, 1);
    return 1;
}

/* A count hook on the thread's state from its start, so every coroutine
 * created there inherits it (hooks are per coroutine): once the thread is
 * cancelled, its Lua code gets the error registry["luna.cancel"] within
 * CANCEL_EVERY instructions, which the runtime's pcall, xpcall and
 * coroutine.resume let through. Nothing is set from another pthread: the
 * caller only raises the flag. */
static void cancel_hook(lua_State *L, lua_Debug *ar) {
    (void)ar;
    lua_getfield(L, LUA_REGISTRYINDEX, SELF);
    Thread *t = (Thread *)lua_touserdata(L, -1);
    lua_pop(L, 1);
    if (t && __atomic_load_n(&t->cancelled, __ATOMIC_ACQUIRE)) {
        lua_getfield(L, LUA_REGISTRYINDEX, "luna.cancel");
        lua_error(L);
    }
}

static int cancel_tostring(lua_State *L) {
    lua_pushliteral(L, "async.thread: cancelled");
    return 1;
}

static void *thread_main(void *arg) {
    Thread *t = (Thread *)arg;
    lua_State *L = t->L;
    lua_settop(L, 0);
    lua_pushcfunction(L, thread_traceback);
    lua_getfield(L, LUA_REGISTRYINDEX, START);
    int n = t->nargs + 1; /* the function and its arguments (nil ones too) */
    lua_pushnil(L);
    lua_setfield(L, LUA_REGISTRYINDEX, START);
    int status;
    if (!lua_checkstack(L, n + 1)) {
        lua_settop(L, 1);
        lua_pushliteral(L, "async.thread: too many arguments");
        status = LUA_ERRRUN;
    } else {
        for (int i = 1; i <= n; ++i)
            lua_rawgeti(L, 2, i);
        lua_remove(L, 2);
        status = lua_pcall(L, t->nargs, LUA_MULTRET, 1);
    }
    t->ok = status == 0;
    t->nresults = lua_gettop(L) - 1;
    /* The tasks the thread's own @std.async left: its exit policy. */
    lua_getfield(L, LUA_REGISTRYINDEX, "luna.yield");
    if (lua_istable(L, -1)) {
        lua_getfield(L, -1, "on_exit");
        if (lua_isfunction(L, -1)) {
            lua_pushboolean(L, !t->ok);
            if (lua_pcall(L, 1, 0, 0) != 0)
                lua_pop(L, 1);
        } else {
            lua_pop(L, 1);
        }
    }
    lua_pop(L, 1);
    uint64_t one = 1;
    while (write(t->done_fd, &one, sizeof one) < 0 && errno == EINTR) {
    }
    return NULL;
}

static Thread *check_thread(lua_State *L) {
    return (Thread *)luaL_checkudata(L, 1, THREAD_TYPE);
}

static void join(Thread *t) {
    if (t->started && !t->joined) {
        pthread_join(t->id, NULL);
        t->joined = 1;
    }
}

/* What the protected preparation of a thread's state needs. */
typedef struct {
    lua_State *from;
    Thread *t;
    const char *bytecode;
    size_t size;
    int nargs;
} Start;

/* Prepares the thread's state (protected: out of memory is an error, not
 * a panic): its Thread in the registry, and START = {function, arguments
 * copied from the caller}. */
static int prepare(lua_State *L) {
    Start *s = (Start *)lua_touserdata(L, 1);
    lua_pushlightuserdata(L, s->t);
    lua_setfield(L, LUA_REGISTRYINDEX, SELF);
    lua_newtable(L); /* the cancellation: a value of its own */
    lua_createtable(L, 0, 1);
    lua_pushcfunction(L, cancel_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_setmetatable(L, -2);
    lua_setfield(L, LUA_REGISTRYINDEX, "luna.cancel");
    lua_createtable(L, s->nargs + 1, 0);
    if (luaL_loadbuffer(L, s->bytecode, s->size, "=async.thread") != 0)
        return lua_error(L);
    lua_rawseti(L, -2, 1);
    const char *bad = copy_values(s->from, s->nargs, L);
    if (bad) {
        lua_pushfstring(L, "async.thread: an argument cannot be copied to the thread: a %s cannot be copied", bad);
        return lua_error(L);
    }
    for (int i = s->nargs; i >= 1; --i)
        lua_rawseti(L, -1 - i, i + 1);
    lua_setfield(L, LUA_REGISTRYINDEX, START);
    return 0;
}

/* thread_start(bytecode, ...) -> handle | nil, message, code. The function
 * comes as string.dump's bytecode; the arguments are copied now. Wrong
 * arguments raise a message without a position (async.lua raises it
 * again at the caller). */
static int c_thread_start(lua_State *L) {
    size_t size;
    const char *bytecode = luaL_checklstring(L, 1, &size);
    int nargs = lua_gettop(L) - 1;
    lua_getfield(L, LUA_REGISTRYINDEX, "luna.new_state");
    const struct state_factory *factory = (const struct state_factory *)lua_touserdata(L, -1);
    lua_pop(L, 1);
    if (!factory) {
        lua_pushliteral(L, "async.thread: this program has no state factory (it does not run on luna's runtime)");
        return lua_error(L);
    }

    Thread *t = (Thread *)lua_newuserdata(L, sizeof *t);
    memset(t, 0, sizeof *t);
    t->done_fd = -1;
    luaL_getmetatable(L, THREAD_TYPE);
    lua_setmetatable(L, -2);
    lua_insert(L, 2); /* handle, then the arguments */

    t->L = factory->make(L);
    if (!t->L)
        return luna_std_fail_errno(L, "async.thread", "lua_newstate", ENOMEM);
    Start start = {L, t, bytecode, size, nargs};
    if (lua_cpcall(t->L, prepare, &start) != 0) {
        lua_pushstring(L, lua_tostring(t->L, -1));
        return lua_error(L);
    }
    lua_sethook(t->L, cancel_hook, LUA_MASKCOUNT, CANCEL_EVERY);
    t->nargs = nargs;
    t->done_fd = eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC);
    if (t->done_fd < 0)
        return luna_std_fail_errno(L, "async.thread", "eventfd", errno);
    /* Signals go to the program's main thread only: the new pthread starts
     * with every signal blocked (a handler of @std.signal or @std.process
     * must never run on it). */
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setstacksize(&attr, STACK_SIZE);
    sigset_t all, old;
    sigfillset(&all);
    pthread_sigmask(SIG_SETMASK, &all, &old);
    int err = pthread_create(&t->id, &attr, thread_main, t);
    pthread_sigmask(SIG_SETMASK, &old, NULL);
    pthread_attr_destroy(&attr);
    if (err != 0)
        return luna_std_fail_errno(L, "async.thread", "pthread_create", err);
    t->started = 1;
    lua_settop(L, 2);
    return 1;
}

/* handle:fd() -> the eventfd, readable once the function returned */
static int thread_fd(lua_State *L) {
    lua_pushinteger(L, check_thread(L)->done_fd);
    return 1;
}

/* handle:cancel(): the thread's Lua code stops (cancel_hook). */
static int thread_cancel(lua_State *L) {
    Thread *t = check_thread(L);
    __atomic_store_n(&t->cancelled, 1, __ATOMIC_RELEASE);
    return 0;
}

static void close_thread(Thread *t) {
    if (t->L) {
        lua_close(t->L);
        t->L = NULL;
    }
    if (t->done_fd >= 0) {
        close(t->done_fd);
        t->done_fd = -1;
    }
}

/* handle:result() -> true, results... | false, error, traceback, once the
 * thread ended (its eventfd was readable): it is joined, the values are
 * copied, and its state and eventfd closed. */
static int thread_result(lua_State *L) {
    Thread *t = check_thread(L);
    if (!t->L)
        return luaL_error(L, "async.thread: the result was taken already");
    join(t);
    lua_State *T = t->L;
    int count = t->ok ? t->nresults : 1;
    lua_pushboolean(L, t->ok);
    const char *bad = copy_values(T, count, L);
    if (bad) {
        lua_pop(L, 1);
        lua_pushboolean(L, 0);
        lua_pushfstring(L, "async.thread: a result cannot be copied back: a %s cannot be copied", bad);
        count = 1;
    }
    if (!t->ok) {
        lua_getfield(T, LUA_REGISTRYINDEX, "std.async.thread.trace");
        lua_pushstring(L, lua_tostring(T, -1));
        lua_pop(T, 1);
        count = 2;
    }
    close_thread(t);
    return 1 + count;
}

static int thread_gc(lua_State *L) {
    Thread *t = check_thread(L);
    __atomic_store_n(&t->cancelled, 1, __ATOMIC_RELEASE);
    join(t);
    close_thread(t);
    return 0;
}

void luna_std_async_thread_register(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"fd", thread_fd},
        {"cancel", thread_cancel},
        {"result", thread_result},
        {NULL, NULL},
    };
    luaL_newmetatable(L, THREAD_TYPE);
    lua_pushcfunction(L, thread_gc);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);
    /* The module table is on top: add thread_start. */
    lua_pushcfunction(L, c_thread_start);
    lua_setfield(L, -2, "thread_start");
}
