/*
 *  ____________________________________
 * / luna/src/std/sandbox/native.c      \
 * |                                    |
 * | @std.sandbox core: Lua states with |
 * | limits, values copied in and out   |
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
#include "std/int64.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifdef _WIN32
/* The monotonic clock is QueryPerformanceCounter (mingw's clock_gettime comes from winpthreads, not msvcrt). */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#endif

/* The core of @std.sandbox (internals/specs/std-sandbox.md): a box is a Lua
 * state made by luna's runtime as a thread's is (registry["luna.new_state"]),
 * driven by the program's thread: every call copies its arguments in, runs
 * the box's dispatcher (internal/boot.lua) under limits and copies the
 * results out.
 *
 * Limits. A count hook on the box's state (coroutines inherit it) looks, every
 * CHECK_EVERY instructions, at the instruction count, the monotonic clock,
 * the interrupt flag and the memory flag. The state's allocator counts bytes
 * and refuses growth past the limit. Whatever stops a call raises the box's
 * registry["luna.cancel"], the value luna's pcall, xpcall and coroutine.resume
 * let through (as an async.thread's cancellation): Lua code in the box
 * cannot catch it.
 *
 * What the hook cannot reach: one C function that runs long (a pattern with catastrophic backtracking,
 * a huge string.rep) is looked at only when it returns, as the hook runs between VM instructions; and
 * Lua finalizers run with hooks off, so the box can make none (boot.lua). */

#define BOX_TYPE "std.sandbox.box"
#define FUNCTION_TYPE "std.sandbox.function"
#define SELF "std.sandbox.self"         /* the box's registry: its Box */
#define DISPATCH "std.sandbox.dispatch" /* the box's registry: its dispatcher */
#define HANDLER "std.sandbox.handler"   /* the box's registry: its message handler */
#define FUNCTIONS "std.sandbox.fns"     /* the box's registry: id -> function, for the Function objects */
#define CHECK_EVERY 1000                /* instructions between two looks at the limits */
#define RESERVE (64 * 1024)             /* bytes past the memory limit that error handling may use */
#define MAX_LIMIT 4611686018427387904.0 /* 2^62: the largest memory limit kept (a bigger one is this) */
#define WAKE_EVERY 0.05                 /* the longest an async wait inside a call may sleep (seconds) */

/* runtime.h's struct luna_state_factory (not included: @std depends only
 * on Lua). */
struct state_factory {
    lua_State *(*make)(lua_State *from);
};

/* Why a call was stopped. */
enum { STOP_NONE, STOP_MEMORY, STOP_INSTRUCTIONS, STOP_TIMEOUT, STOP_INTERRUPTED };

typedef struct {
    lua_State *L;                        /* the box's state; NULL once closed */
    lua_State *caller;                   /* the program's state of the call that runs */
    int running;                         /* a call is in progress */
    int stop;                            /* STOP_*: why the call is being stopped */
    int interrupt;                       /* set from anywhere (an atomic flag), cleared when a call starts */
    size_t used;                         /* bytes the state holds */
    size_t memory_limit;                 /* 0: none */
    int exceeded;                        /* the allocator refused growth during this call */
    double instruction_limit;            /* 0: none */
    double instructions;                 /* counted by the hook during this call */
    double timeout;                      /* seconds per call, 0: none */
    double deadline;                     /* the monotonic time the call must end by, 0: none */
    const volatile sig_atomic_t *signal_pending; /* @std.signal's flag, or NULL */
    int *dead;                           /* ids of Function objects collected while a call ran */
    size_t dead_count, dead_capacity;
} Box;

typedef struct {
    Box *box;
    int ref;
} Function;

static double monotonic(void) {
#ifdef _WIN32
    LARGE_INTEGER count, frequency;
    QueryPerformanceFrequency(&frequency);
    QueryPerformanceCounter(&count);
    return (double)count.QuadPart / (double)frequency.QuadPart;
#else
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
#endif
}

/* --- The allocator ------------------------------------------------------------- */

static void *box_alloc(void *ud, void *ptr, size_t osize, size_t nsize) {
    Box *b = (Box *)ud;
    size_t old = ptr ? osize : 0;
    if (nsize == 0) {
        free(ptr);
        b->used -= old;
        return NULL;
    }
    if (nsize > old && b->memory_limit) {
        size_t ceiling = b->memory_limit + (b->exceeded ? RESERVE : 0);
        if (b->used - old + nsize > ceiling) {
            b->exceeded = 1;
            return NULL;
        }
    }
    void *block = realloc(ptr, nsize);
    if (!block)
        return NULL;
    b->used = b->used - old + nsize;
    return block;
}

/* --- Values crossing ------------------------------------------------------------ */

/* Who is copying: set around every copy (thread-local: boxes work in any thread). */
typedef struct {
    Box *box;
    int box_index; /* where the program's state holds the Box userdata, to keep it alive from a Function */
} CopyScope;

static __thread CopyScope *copy_context;

static const char *sandbox_other(lua_State *from, int index, lua_State *to);
#define LUNA_COPY_OTHER sandbox_other
#include "std/async/copy.h"

/* Pushes a Function object on the program's state: the box's function at
 * `index` of the box's state, by number. */
static void push_function_object(lua_State *to, Box *box, int box_index, int ref) {
    Function *f = (Function *)lua_newuserdata(to, sizeof *f);
    f->box = box;
    f->ref = ref;
    luaL_getmetatable(to, FUNCTION_TYPE);
    lua_setmetatable(to, -2);
    lua_createtable(to, 1, 0); /* its environment keeps the box alive */
    lua_pushvalue(to, box_index);
    lua_rawseti(to, -2, 1);
    lua_setfenv(to, -2);
}

static int is_function_object(lua_State *L, int index) {
    if (lua_type(L, index) != LUA_TUSERDATA || !lua_getmetatable(L, index))
        return 0;
    luaL_getmetatable(L, FUNCTION_TYPE);
    int same = lua_rawequal(L, -1, -2);
    lua_pop(L, 2);
    return same;
}

/* What the copier does with a function or a userdata (copy.h): a function
 * of the box going out becomes a Function object, a Function object going
 * back into its box becomes the function again, and an int64 is an int64. */
static const char *sandbox_other(lua_State *from, int index, lua_State *to) {
    CopyScope *c = copy_context;
    int type = lua_type(from, index);
    if (c && type == LUA_TFUNCTION && from == c->box->L) {
        lua_getfield(from, LUA_REGISTRYINDEX, FUNCTIONS);
        int functions = lua_gettop(from);
        lua_pushvalue(from, index < 0 ? index - 1 : index);
        int ref = luaL_ref(from, functions);
        lua_pop(from, 1);
        push_function_object(to, c->box, c->box_index, ref);
        return NULL;
    }
    if (type == LUA_TUSERDATA) {
        const luna_int64 *x = luna_int64_test(from, index);
        if (x) {
            luna_int64_push(to, x->bits, x->is_unsigned);
            return NULL;
        }
        if (c && to == c->box->L && is_function_object(from, index)) {
            Function *f = (Function *)lua_touserdata(from, index);
            if (f->box == c->box && f->ref != LUA_NOREF) {
                lua_getfield(to, LUA_REGISTRYINDEX, FUNCTIONS);
                lua_rawgeti(to, -1, f->ref);
                lua_remove(to, -2);
                return NULL;
            }
            return "sandbox function of another box";
        }
    }
    return lua_typename(from, type);
}

/* --- Limits ---------------------------------------------------------------------- */

static Box *self_of(lua_State *L) {
    lua_getfield(L, LUA_REGISTRYINDEX, SELF);
    Box *b = (Box *)lua_touserdata(L, -1);
    lua_pop(L, 1);
    return b;
}

/* The program's signal handlers cannot run while its state sits in a call of
 * the box (its hook runs on its own instructions): the box looks at what
 * @std.signal says is pending and runs the handlers, so that one of them
 * can call box:interrupt(). Their errors are dropped. */
static void run_signal_handlers(Box *b) {
    lua_State *P = b->caller;
    if (!P || !lua_checkstack(P, 6))
        return;
    lua_getglobal(P, "package");
    lua_getfield(P, -1, "loaded");
    lua_getfield(P, -1, "@std.signal.native");
    if (lua_istable(P, -1)) {
        lua_getfield(P, -1, "dispatch");
        if (lua_isfunction(P, -1)) {
            if (lua_pcall(P, 0, 0, 0) != 0)
                lua_pop(P, 1);
        } else {
            lua_pop(P, 1);
        }
    }
    lua_pop(P, 3);
}

/* Looks at the limits; raises the box's cancellation when the call must
 * stop (never returns then). */
static void poll_limits(lua_State *L, Box *b) {
    if (!b->stop) {
        if (b->signal_pending && *b->signal_pending)
            run_signal_handlers(b);
        if (b->exceeded)
            b->stop = STOP_MEMORY;
        else if (__atomic_load_n(&b->interrupt, __ATOMIC_ACQUIRE))
            b->stop = STOP_INTERRUPTED;
        else if (b->instruction_limit && b->instructions >= b->instruction_limit)
            b->stop = STOP_INSTRUCTIONS;
        else if (b->deadline && monotonic() >= b->deadline)
            b->stop = STOP_TIMEOUT;
    }
    if (b->stop) {
        lua_getfield(L, LUA_REGISTRYINDEX, "luna.cancel");
        lua_error(L);
    }
}

static void box_hook(lua_State *L, lua_Debug *ar) {
    (void)ar;
    Box *b = self_of(L);
    if (!b || !b->running)
        return;
    b->instructions += CHECK_EVERY;
    poll_limits(L, b);
}

/* check(): what @std.async asks before it sleeps inside a call
 * (registry["luna.yield"].bound): raises when the call must stop, else the
 * longest the wait may last, so the limits are looked at while it waits. */
static int c_check(lua_State *L) {
    Box *b = self_of(L);
    if (!b || !b->running)
        return 0;
    poll_limits(L, b);
    lua_pushnumber(L, WAKE_EVERY);
    return 1;
}

/* --- Calls ----------------------------------------------------------------------- */

static int fail3(lua_State *L, const char *message, const char *code) {
    lua_pushnil(L);
    lua_pushstring(L, message);
    lua_pushstring(L, code);
    return 3;
}

static void release_dead(Box *b) {
    if (!b->L || b->dead_count == 0)
        return;
    lua_getfield(b->L, LUA_REGISTRYINDEX, FUNCTIONS);
    for (size_t i = 0; i < b->dead_count; ++i)
        luaL_unref(b->L, -1, b->dead[i]);
    lua_pop(b->L, 1);
    b->dead_count = 0;
}

typedef struct {
    lua_State *P;
    Box *box;
    const char *op;
    int fn_ref;  /* a call of a Function: its function's number, else LUA_NOREF */
    int nargs;   /* the arguments on top of the program's state */
    int box_index;
    int use_deadline;
    int pushed;  /* what the call left on the program's state */
    int copy_failed;
    const char *bad;
} Call;

/* Pushes the message and the code of a stopped call. */
static void push_stop(lua_State *P, Box *b) {
    switch (b->stop) {
    case STOP_MEMORY:
        lua_pushfstring(P, "sandbox: memory limit (%f bytes) reached", (lua_Number)b->memory_limit);
        lua_pushliteral(P, "memory");
        break;
    case STOP_INSTRUCTIONS:
        lua_pushfstring(P, "sandbox: instruction limit (%f) reached", (lua_Number)b->instruction_limit);
        lua_pushliteral(P, "instructions");
        break;
    case STOP_TIMEOUT:
        lua_pushfstring(P, "sandbox: time limit (%f seconds) reached", b->timeout);
        lua_pushliteral(P, "timeout");
        break;
    default:
        lua_pushliteral(P, "sandbox: interrupted");
        lua_pushliteral(P, "interrupted");
        break;
    }
}

/* The call itself, in the box's state under lua_cpcall (so that an error
 * while copying is a status, never a panic). Leaves the answer on the
 * program's state: the results, or nil, message, code. */
static int do_call(lua_State *L) {
    Call *c = (Call *)lua_touserdata(L, 1);
    Box *b = c->box;
    lua_State *P = c->P;
    CopyScope ctx = {b, c->box_index};
    lua_settop(L, 0);
    lua_getfield(L, LUA_REGISTRYINDEX, HANDLER);
    lua_getfield(L, LUA_REGISTRYINDEX, DISPATCH);
    lua_pushstring(L, c->op);
    if (c->fn_ref != LUA_NOREF) {
        lua_getfield(L, LUA_REGISTRYINDEX, FUNCTIONS);
        lua_rawgeti(L, -1, c->fn_ref);
        lua_remove(L, -2);
    }
    if (!lua_checkstack(L, c->nargs + 8)) {
        c->copy_failed = 1;
        c->bad = "too many arguments";
        return 0;
    }
    copy_context = &ctx;
    const char *bad = luna_copy_values(P, c->nargs, L);
    copy_context = NULL;
    if (bad) {
        c->copy_failed = 1;
        c->bad = bad;
        return 0;
    }
    int nargs = lua_gettop(L) - 1 - 1; /* above the handler and the dispatcher: op, [fn], arguments */

    b->running = 1;
    b->stop = STOP_NONE;
    b->exceeded = 0;
    b->instructions = 0;
    __atomic_store_n(&b->interrupt, 0, __ATOMIC_RELEASE);
    b->deadline = (b->timeout > 0 && c->use_deadline) ? monotonic() + b->timeout : 0;
    b->caller = P;
    int status = lua_pcall(L, nargs, LUA_MULTRET, 1);
    b->running = 0;
    b->caller = NULL;

    int exceeded = b->exceeded;
    b->exceeded = 0;
    if (b->stop == STOP_NONE && exceeded)
        b->stop = STOP_MEMORY;
    int top = lua_gettop(L);
    int before = lua_gettop(P);

    if (b->stop) {
        push_stop(P, b);
        lua_pushnil(P);
        lua_insert(P, -3);
        if (b->stop == STOP_MEMORY) {
            /* Outside the limits, so no Lua code may run here: a finalizer would be one, and a Lua
             * finalizer runs with the hooks off, whatever it does (Lua 5.1). boot.lua gives the box no
             * way to make one (no newproxy, no way to a userdata's metatable); only C finalizers exist. */
            lua_settop(L, 0);
            lua_gc(L, LUA_GCCOLLECT, 0);
        }
        b->stop = STOP_NONE;
        c->pushed = lua_gettop(P) - before;
        return 0;
    }
    if (status == 0) {
        /* [handler, "ok", results...] or [handler, "syntax", message] */
        const char *kind = lua_tostring(L, 2);
        if (kind && strcmp(kind, "ok") == 0) {
            copy_context = &ctx;
            const char *unsupported = luna_copy_values(L, top - 2, P);
            copy_context = NULL;
            if (unsupported) {
                lua_pushnil(P);
                lua_pushfstring(P, "sandbox: cannot copy a %s", unsupported);
                lua_pushliteral(P, "invalid");
            }
        } else {
            lua_pushnil(P);
            lua_pushstring(P, lua_tostring(L, 3));
            lua_pushliteral(P, "syntax");
        }
        c->pushed = lua_gettop(P) - before;
        return 0;
    }
    /* A failure: the error value is on top. */
    if (status == LUA_ERRMEM) {
        lua_pushnil(P);
        lua_pushliteral(P, "sandbox: not enough memory");
        lua_pushliteral(P, "memory");
    } else if (lua_type(L, -1) == LUA_TSTRING) {
        lua_pushnil(P);
        lua_pushstring(P, lua_tostring(L, -1));
        lua_pushliteral(P, "runtime");
    } else {
        lua_pushnil(P);
        copy_context = &ctx;
        const char *unsupported = luna_copy_values(L, 1, P);
        copy_context = NULL;
        if (unsupported) {
            /* Never `tostring` here: this is the program's side, outside the limits, and the value is the
             * box's (the dispatcher's handler already turned a function, a userdata or a thread to text,
             * inside the call). */
            lua_pushfstring(P, "sandbox: an error value that cannot be copied (it holds a %s)", unsupported);
        }
        lua_pushliteral(P, "runtime");
    }
    lua_settop(L, 0);
    c->pushed = lua_gettop(P) - before;
    return 0;
}

/* Runs a call of `box` (the userdata at `box_index` of `P`): `op`, an optional
 * function and the `nargs` values on top of `P`. Pushes the answer on `P`
 * and returns how many values. */
static int run_call(lua_State *P, Box *b, int box_index, const char *op, int fn_ref, int nargs, int use_deadline) {
    if (b->running)
        return fail3(P, "sandbox: the box is running a call", "busy");
    release_dead(b);
    Call c = {P, b, op, fn_ref, nargs, box_index, use_deadline, 0, 0, NULL};
    int base = lua_gettop(P) - nargs;
    int status = lua_cpcall(b->L, do_call, &c);
    copy_context = NULL;
    b->running = 0;
    if (status == LUA_ERRMEM) {
        lua_settop(b->L, 0);
        lua_settop(P, base);
        return fail3(P, "sandbox: not enough memory", "memory");
    }
    if (status != 0) {
        const char *message = lua_tostring(b->L, -1);
        lua_pushnil(P);
        lua_pushfstring(P, "sandbox: %s", message ? message : "error");
        lua_pushliteral(P, "runtime");
        lua_settop(b->L, 0);
        return 3;
    }
    if (c.copy_failed) {
        /* Nothing ran. */
        lua_settop(b->L, 0);
        lua_pushnil(P);
        lua_pushfstring(P, "sandbox: cannot copy a %s", c.bad);
        lua_pushliteral(P, "invalid");
        return 3;
    }
    return c.pushed;
}

static Box *check_box(lua_State *L) {
    return (Box *)luaL_checkudata(L, 1, BOX_TYPE);
}

static Box *open_box(lua_State *L) {
    Box *b = check_box(L);
    if (!b->L)
        luaL_error(L, "sandbox: the box is closed");
    return b;
}

/* box:call(op, ...) -> the results, or nil, message, code */
static int c_call(lua_State *L) {
    Box *b = open_box(L);
    const char *op = luaL_checkstring(L, 2);
    int nargs = lua_gettop(L) - 2;
    return run_call(L, b, 1, op, LUA_NOREF, nargs, 1);
}

/* box:pump_call(op, ...): the same, for the calls that wait for the outside
 * (the box's time limit does not count them). */
static int c_wait_call(lua_State *L) {
    Box *b = open_box(L);
    const char *op = luaL_checkstring(L, 2);
    int nargs = lua_gettop(L) - 2;
    return run_call(L, b, 1, op, LUA_NOREF, nargs, 0);
}

static int c_memory(lua_State *L) {
    Box *b = open_box(L);
    lua_pushnumber(L, (lua_Number)b->used);
    return 1;
}

static int c_interrupt(lua_State *L) {
    Box *b = check_box(L);
    __atomic_store_n(&b->interrupt, 1, __ATOMIC_RELEASE);
    return 0;
}

static void close_box(Box *b) {
    if (b->L) {
        lua_State *L = b->L;
        b->L = NULL;
        lua_close(L);
    }
    free(b->dead);
    b->dead = NULL;
    b->dead_count = b->dead_capacity = 0;
}

static int c_close(lua_State *L) {
    Box *b = check_box(L);
    if (b->running)
        return luaL_error(L, "sandbox: the box is running a call");
    close_box(b);
    return 0;
}

static int box_gc(lua_State *L) {
    Box *b = check_box(L);
    if (!b->running)
        close_box(b);
    return 0;
}

/* --- Function objects ---------------------------------------------------------------- */

/* fn(...) -> the results, or nil, message, code (a closed box: nil, message, "closed") */
static int function_call(lua_State *L) {
    Function *f = (Function *)luaL_checkudata(L, 1, FUNCTION_TYPE);
    Box *b = f->box;
    if (!b->L || f->ref == LUA_NOREF)
        return fail3(L, "sandbox: the box is closed", "closed");
    lua_getfenv(L, 1);
    lua_rawgeti(L, -1, 1); /* the Box userdata, above the arguments */
    lua_remove(L, -2);
    int nargs = lua_gettop(L) - 2;
    lua_insert(L, 2); /* below the arguments, so that they are on top */
    return run_call(L, b, 2, "fn", f->ref, nargs, 1);
}

static int function_gc(lua_State *L) {
    Function *f = (Function *)luaL_checkudata(L, 1, FUNCTION_TYPE);
    Box *b = f->box;
    if (b->L && f->ref != LUA_NOREF) {
        if (b->dead_count == b->dead_capacity) {
            size_t capacity = b->dead_capacity ? b->dead_capacity * 2 : 16;
            int *grown = (int *)realloc(b->dead, capacity * sizeof *grown);
            if (!grown)
                return 0; /* the number stays taken until the box ends */
            b->dead = grown;
            b->dead_capacity = capacity;
        }
        b->dead[b->dead_count++] = f->ref;
    }
    f->ref = LUA_NOREF;
    return 0;
}

static int function_tostring(lua_State *L) {
    luaL_checkudata(L, 1, FUNCTION_TYPE);
    lua_pushfstring(L, "sandbox function: %p", lua_touserdata(L, 1));
    return 1;
}

/* --- Making a box ----------------------------------------------------------------------- */

typedef struct {
    lua_State *P;
    Box *box;
    const char *bytecode;
    size_t size;
    int options; /* where the program's state holds the options table for the box's boot */
} Start;

static int cancel_tostring(lua_State *L) {
    lua_pushliteral(L, "sandbox: stopped by the host");
    return 1;
}

/* In the box's state, protected: its marks in the registry, the cancellation
 * value, and the result of boot(options). */
static int prepare(lua_State *L) {
    Start *s = (Start *)lua_touserdata(L, 1);
    lua_pushlightuserdata(L, s->box);
    lua_setfield(L, LUA_REGISTRYINDEX, SELF);
    lua_newtable(L);
    lua_createtable(L, 0, 1);
    lua_pushcfunction(L, cancel_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_setmetatable(L, -2);
    lua_setfield(L, LUA_REGISTRYINDEX, "luna.cancel");
    lua_newtable(L);
    lua_setfield(L, LUA_REGISTRYINDEX, FUNCTIONS);
    if (luaL_loadbuffer(L, s->bytecode, s->size, "=sandbox.boot") != 0)
        return lua_error(L);
    lua_pushvalue(s->P, s->options);
    const char *bad = luna_copy_values(s->P, 1, L);
    lua_pop(s->P, 1);
    if (bad)
        return luaL_error(L, "the options cannot be copied: a %s", bad);
    lua_call(L, 1, 2);
    lua_setfield(L, LUA_REGISTRYINDEX, HANDLER);
    lua_setfield(L, LUA_REGISTRYINDEX, DISPATCH);
    /* Async waits inside a call look at the limits (async.lua's step). */
    lua_getfield(L, LUA_REGISTRYINDEX, "luna.yield");
    if (lua_istable(L, -1)) {
        lua_pushcfunction(L, c_check);
        lua_setfield(L, -2, "bound");
    }
    lua_pop(L, 1);
    return 0;
}

/* new(bytecode, limits, options) -> box | nil, message, code */
static int c_new(lua_State *P) {
    size_t size;
    const char *bytecode = luaL_checklstring(P, 1, &size);
    luaL_checktype(P, 2, LUA_TTABLE);
    luaL_checktype(P, 3, LUA_TTABLE);
    lua_getfield(P, LUA_REGISTRYINDEX, "luna.new_state");
    const struct state_factory *factory = (const struct state_factory *)lua_touserdata(P, -1);
    lua_pop(P, 1);
    if (!factory)
        return luaL_error(P, "sandbox.new: this program has no state factory (it does not run on luna's runtime)");

    Box *b = (Box *)lua_newuserdata(P, sizeof *b);
    memset(b, 0, sizeof *b);
    luaL_getmetatable(P, BOX_TYPE);
    lua_setmetatable(P, -2);
    int box_index = lua_gettop(P);

    lua_getfield(P, 2, "memory");
    {
        /* A limit past what a size can hold (or infinite) is no limit worth counting: a very large one. */
        double memory = lua_tonumber(P, -1);
        if (memory != memory || memory < 0)
            memory = 0;
        b->memory_limit = memory >= MAX_LIMIT ? (size_t)MAX_LIMIT : (size_t)memory;
        if (memory > 0 && b->memory_limit == 0)
            b->memory_limit = 1;
    }
    lua_getfield(P, 2, "instructions");
    b->instruction_limit = lua_tonumber(P, -1);
    lua_getfield(P, 2, "timeout");
    b->timeout = lua_tonumber(P, -1);
    lua_pop(P, 3);

    b->L = factory->make(P);
    if (!b->L)
        return fail3(P, "sandbox.new: not enough memory for the state", "memory");
    b->used = (size_t)lua_gc(b->L, LUA_GCCOUNT, 0) * 1024 + (size_t)lua_gc(b->L, LUA_GCCOUNTB, 0);
    lua_setallocf(b->L, box_alloc, b);
    lua_getfield(P, LUA_REGISTRYINDEX, "luna.signal_pending");
    b->signal_pending = (const volatile sig_atomic_t *)lua_touserdata(P, -1);
    lua_pop(P, 1);

    Start start = {P, b, bytecode, size, 3};
    CopyScope ctx = {b, box_index};
    copy_context = &ctx;
    int status = lua_cpcall(b->L, prepare, &start);
    copy_context = NULL;
    if (status != 0) {
        const char *message = lua_tostring(b->L, -1);
        char text[512];
        snprintf(text, sizeof text, "sandbox.new: %s", message ? message : "the state could not be set up");
        int memory = status == LUA_ERRMEM || b->exceeded;
        close_box(b);
        return fail3(P, text, memory ? "memory" : "invalid");
    }
    b->exceeded = 0;
    lua_sethook(b->L, box_hook, LUA_MASKCOUNT, CHECK_EVERY);
    lua_settop(P, box_index);
    return 1;
}

int luaopen_std_sandbox_native(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"call", c_call},
        {"wait_call", c_wait_call},
        {"memory", c_memory},
        {"interrupt", c_interrupt},
        {"close", c_close},
        {NULL, NULL},
    };
    luaL_newmetatable(L, BOX_TYPE);
    lua_pushcfunction(L, box_gc);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);

    luaL_newmetatable(L, FUNCTION_TYPE);
    lua_pushcfunction(L, function_call);
    lua_setfield(L, -2, "__call");
    lua_pushcfunction(L, function_gc);
    lua_setfield(L, -2, "__gc");
    lua_pushcfunction(L, function_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_pushboolean(L, 0);
    lua_setfield(L, -2, "__metatable");
    lua_pop(L, 1);

    lua_newtable(L);
    lua_pushcfunction(L, c_new);
    lua_setfield(L, -2, "new");
    return 1;
}
