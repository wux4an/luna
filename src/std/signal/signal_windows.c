/*
 *  _______________________________________
 * / luna/src/std/signal/win32.c          \
 * |                                       |
 * | @std.signal core: signals recorded in |
 * | C, handled at safe points             |
 * |                                       |
 * | License: MPL 2.0                      |
 * |                                       |
 * \ Copyright (c) 2026 wux4an             /
 *  ---------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifdef _WIN32

#include "std/std.h"

#include "lauxlib.h"
#include "lstate.h" /* G(L)->mainthread */
#include "lua.h"

#include <signal.h>
#include <string.h>
#include <time.h>
#include <windows.h>

/* The signals @std.signal handles (internals/specs/std-signal.md). */
/* Windows has no POSIX signals: the console's events stand for four of them (Ctrl-C is INT, Ctrl-Break is QUIT, the
 * console closing or the user logging off is HUP, the system shutting down is TERM), and `raise` runs the handler. */
#define SIG_HUP_W 1
#define SIG_INT_W 2
#define SIG_QUIT_W 3
#define SIG_TERM_W 15
static const struct {
    int number;
    const char *name;
} SIGNALS[] = {
    {SIG_INT_W, "INT"},
    {SIG_TERM_W, "TERM"},
    {SIG_HUP_W, "HUP"},
    {SIG_QUIT_W, "QUIT"},
};
#define SIGNAL_COUNT (sizeof SIGNALS / sizeof SIGNALS[0])
#define HANDLERS "std.signal.handlers"

/* Set by the C handler, read and cleared by Lua code at a safe point: the
 * handler only records the signal and asks for a hook on the main thread
 * (as lua.c turns SIGINT into an error), so no Lua runs inside it. */
static volatile sig_atomic_t pending[SIGNAL_COUNT];
/* Some signal waits for dispatch_hook. Published as registry
 * ["luna.signal_pending"] (a light userdata): a module about to block in
 * the main thread checks it with signals blocked, then waits with ppoll
 * and the program's mask, so a signal that came just before the wait is
 * never lost in it (@std.net's poll). */
static volatile sig_atomic_t undispatched;
static lua_State *main_thread;
/* The hook the program had (debug.sethook), put back before dispatching. */
static lua_Hook saved_hook;
static int saved_mask, saved_count;

static void dispatch_hook(lua_State *L, lua_Debug *ar);

/* A way out for a program stuck where no Lua instruction runs (a pattern match gone wrong inside one C
 * function): the REPL asks that a second `number` within `window` ms of the one before, while the handler of
 * the first has not run (`settle` says it did), ends the process with `status` from the C handler itself. */
static volatile sig_atomic_t escalate_number;
static volatile sig_atomic_t escalate_status;
static volatile long long escalate_window_ms;
static volatile long long escalate_last_ms = -1;

static long long monotonic_ms(void) {
    return (long long)GetTickCount64();
}

/* Asks for dispatch_hook at the next instruction of the main thread
 * (unless it is already there: what is installed is the state, so a
 * program that replaces the hook cannot leave a signal stuck). */
static void arm(void) {
    lua_State *L = main_thread;
    if (!L || lua_gethook(L) == dispatch_hook)
        return;
    saved_hook = lua_gethook(L);
    saved_mask = lua_gethookmask(L);
    saved_count = lua_gethookcount(L);
    lua_sethook(L, dispatch_hook, LUA_MASKCALL | LUA_MASKRET | LUA_MASKCOUNT, 1);
}

static void on_signal(int number) {
    if (escalate_number != 0 && number == escalate_number) {
        long long now = monotonic_ms();
        if (escalate_last_ms >= 0 && now - escalate_last_ms < escalate_window_ms) {
            DWORD ignored;
            WriteFile(GetStdHandle(STD_ERROR_HANDLE), "\n", 1, &ignored, NULL);
            ExitProcess((UINT)escalate_status);
        }
        escalate_last_ms = now;
    }
    for (size_t i = 0; i < SIGNAL_COUNT; ++i) {
        if (SIGNALS[i].number == number)
            pending[i] = 1;
    }
    undispatched = 1;
    arm();
}

/* Runs the handlers of the pending signals, in the order of SIGNALS. A
 * handler that raises propagates from the code it interrupted; the hook
 * is armed again first if more signals are pending, so none is lost. */
static void dispatch(lua_State *L) {
    for (size_t i = 0; i < SIGNAL_COUNT; ++i) {
        if (!pending[i])
            continue;
        pending[i] = 0;
        for (size_t j = i + 1; j < SIGNAL_COUNT; ++j) {
            if (pending[j])
                arm();
        }
        lua_getfield(L, LUA_REGISTRYINDEX, HANDLERS);
        lua_rawgeti(L, -1, SIGNALS[i].number);
        lua_remove(L, -2);
        if (lua_isfunction(L, -1)) {
            lua_pushstring(L, SIGNALS[i].name);
            lua_call(L, 1, 0);
        } else {
            lua_pop(L, 1);
        }
    }
}

static void dispatch_hook(lua_State *L, lua_Debug *ar) {
    (void)ar;
    undispatched = 0;
    lua_sethook(L, saved_hook, saved_mask, saved_count);
    dispatch(L);
}

/* Signals belong to the process, and their handlers run in the program's
 * main state: a thread's state (async.thread; registry["luna.thread"], set
 * by luna's runtime) cannot install or dispatch them. */
static void check_main_state(lua_State *L) {
    lua_getfield(L, LUA_REGISTRYINDEX, "luna.thread");
    int in_thread = lua_toboolean(L, -1);
    lua_pop(L, 1);
    if (in_thread)
        luaL_error(L, "signal: signals are handled by the program's main state, not by a thread (async.thread)");
}

static int check_signal(lua_State *L, int index) {
    const char *name = luaL_checkstring(L, index);
    if (strncmp(name, "SIG", 3) == 0)
        name += 3;
    for (size_t i = 0; i < SIGNAL_COUNT; ++i) {
        if (strcmp(SIGNALS[i].name, name) == 0)
            return SIGNALS[i].number;
    }
    if (strcmp(name, "KILL") == 0 || strcmp(name, "STOP") == 0)
        return luaL_error(L, "signal: %s cannot be handled", name);
    return luaL_error(L, "signal: unknown signal \"%s\"", lua_tostring(L, index));
}

/* 0 default, 1 ignored, 2 ours, per SIGNALS entry */
static int disposition[SIGNAL_COUNT];
static int ctrl_installed;

static BOOL WINAPI on_ctrl(DWORD event) {
    int number;
    switch (event) {
    case CTRL_C_EVENT:
        number = SIG_INT_W;
        break;
    case CTRL_BREAK_EVENT:
        number = SIG_QUIT_W;
        break;
    case CTRL_CLOSE_EVENT:
    case CTRL_LOGOFF_EVENT:
        number = SIG_HUP_W;
        break;
    case CTRL_SHUTDOWN_EVENT:
        number = SIG_TERM_W;
        break;
    default:
        return FALSE;
    }
    for (size_t i = 0; i < SIGNAL_COUNT; ++i) {
        if (SIGNALS[i].number == number) {
            if (disposition[i] == 1)
                return TRUE;
            if (disposition[i] != 2)
                return FALSE;
        }
    }
    on_signal(number);
    return TRUE;
}

static int index_of(int number) {
    for (size_t i = 0; i < SIGNAL_COUNT; ++i)
        if (SIGNALS[i].number == number)
            return (int)i;
    return 0;
}

static void ensure_handler(void) {
    if (!ctrl_installed) {
        SetConsoleCtrlHandler(on_ctrl, TRUE);
        ctrl_installed = 1;
    }
}

/* handle(name, fn): fn runs at the next safe point after the signal. */
static int c_handle(lua_State *L) {
    check_main_state(L);
    int number = check_signal(L, 1);
    luaL_checktype(L, 2, LUA_TFUNCTION);
    lua_getfield(L, LUA_REGISTRYINDEX, HANDLERS);
    lua_pushvalue(L, 2);
    lua_rawseti(L, -2, number);
    disposition[index_of(number)] = 2;
    ensure_handler();
    return 0;
}

static int set_plain(lua_State *L, int state) {
    check_main_state(L);
    int number = check_signal(L, 1);
    lua_getfield(L, LUA_REGISTRYINDEX, HANDLERS);
    lua_pushnil(L);
    lua_rawseti(L, -2, number);
    disposition[index_of(number)] = state;
    ensure_handler();
    return 0;
}

static int c_ignore(lua_State *L) {
    return set_plain(L, 1);
}

static int c_default(lua_State *L) {
    return set_plain(L, 0);
}

static int c_disposition(lua_State *L) {
    int state = disposition[index_of(check_signal(L, 1))];
    lua_pushstring(L, state == 2 ? "handler" : state == 1 ? "ignore" : "default");
    return 1;
}

/* raise(name): the handler (if any) is armed as if the console had sent the event; the default ends the process. */
static int c_raise(lua_State *L) {
    int number = check_signal(L, 1);
    int state = disposition[index_of(number)];
    if (state == 2)
        on_signal(number);
    else if (state == 0)
        ExitProcess(128 + (UINT)number);
    return 0;
}

/* dispatch(): runs the pending handlers now (from any coroutine). */
static int c_dispatch(lua_State *L) {
    check_main_state(L);
    dispatch(L);
    return 0;
}

/* escalate(name, seconds, status): a second signal within `seconds`, while the first one's handler has not run,
 * ends the process with `status`. escalate(name) turns it off. */
static int c_escalate(lua_State *L) {
    check_main_state(L);
    int number = check_signal(L, 1);
    escalate_last_ms = -1;
    if (lua_isnoneornil(L, 2)) {
        escalate_number = 0;
        return 0;
    }
    escalate_window_ms = (long long)(luaL_checknumber(L, 2) * 1000);
    escalate_status = (sig_atomic_t)luaL_checkinteger(L, 3);
    escalate_number = number;
    return 0;
}

/* settle(): the handler of the signal ran: the next one is a first again. */
static int c_settle(lua_State *L) {
    (void)L;
    escalate_last_ms = -1;
    return 0;
}

static int c_names(lua_State *L) {
    lua_createtable(L, SIGNAL_COUNT, 0);
    for (size_t i = 0; i < SIGNAL_COUNT; ++i) {
        lua_pushstring(L, SIGNALS[i].name);
        lua_rawseti(L, -2, (int)i + 1);
    }
    return 1;
}

int luaopen_std_signal_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"handle", c_handle},
        {"ignore", c_ignore},
        {"default", c_default},
        {"disposition", c_disposition},
        {"raise", c_raise},
        {"dispatch", c_dispatch},
        {"names", c_names},
        {"escalate", c_escalate},
        {"settle", c_settle},
        {NULL, NULL},
    };
    lua_getfield(L, LUA_REGISTRYINDEX, "luna.thread");
    if (!lua_toboolean(L, -1))
        main_thread = G(L)->mainthread;
    lua_pop(L, 1);
    lua_pushlightuserdata(L, (void *)&undispatched);
    lua_setfield(L, LUA_REGISTRYINDEX, "luna.signal_pending");
    lua_newtable(L);
    lua_setfield(L, LUA_REGISTRYINDEX, HANDLERS);
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}

#endif
