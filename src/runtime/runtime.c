/*
 *  ____________________________
 * / luna/src/runtime/runtime.c \
 * |                            |
 * | Shared runtime entry       |
 * |                            |
 * | License: MPL 2.0           |
 * |                            |
 * \ Copyright (c) 2026 wux4an  /
 *  ----------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "runtime.h"

#include "lauxlib.h"
#include "lualib.h"

#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#ifdef _WIN32
/* Windows (mingw-w64): the few POSIX calls the runtime makes, and paths with `/` (the C library takes both). */
#include <direct.h>
#include <io.h>
#include <windows.h>
#define O_CLOEXEC 0
#define mkdir(path, mode) _mkdir(path)
static int luna_unsetenv(const char *name) { return _putenv_s(name, ""); }
#define unsetenv luna_unsetenv
static char *luna_realpath(const char *path) { return _fullpath(NULL, path, 0); }
#define realpath(path, resolved) luna_realpath(path)
static int luna_is_absolute(const char *path) {
    return path[0] == '/' || path[0] == '\\' || (path[0] && path[1] == ':');
}
/* The root of a path: "C:/" or "/" (the length of the part that is never removed when climbing). */
static size_t luna_root_length(const char *path) {
    if (path[0] && path[1] == ':')
        return path[2] == '/' || path[2] == '\\' ? 3 : 2;
    return 1;
}

/* Windows: an application manifest saying the process's code page is UTF-8 (Windows 10 1903 and later), so every narrow
 * API (fopen, CreateFileA, getenv, argv, the C runtime's file functions) takes and gives UTF-8, which is what Lua strings
 * hold. It is a resource: RT_MANIFEST (24), id 1, language 0, written by hand as a `.rsrc$01` section (LLD merges and
 * places it; a program has no resource compiler). */
__asm__(
    ".section .rsrc$01,\"dr\"\n"
    ".balign 4\n"
    "luna_rsrc_root:\n"
    ".long 0, 0, 0\n.short 0, 1\n"                         /* type directory: one id entry */
    ".long 24, 0x80000000 + (luna_rsrc_name - luna_rsrc_root)\n"
    "luna_rsrc_name:\n"
    ".long 0, 0, 0\n.short 0, 1\n"
    ".long 1, 0x80000000 + (luna_rsrc_lang - luna_rsrc_root)\n"
    "luna_rsrc_lang:\n"
    ".long 0, 0, 0\n.short 0, 1\n"
    ".long 0, luna_rsrc_entry - luna_rsrc_root\n"
    "luna_rsrc_entry:\n"
    ".rva luna_rsrc_data\n.long luna_rsrc_end - luna_rsrc_data\n.long 0, 0\n"
    "luna_rsrc_data:\n"
    ".ascii \"<?xml version=\\\"1.0\\\" encoding=\\\"UTF-8\\\" standalone=\\\"yes\\\"?>\"\n"
    ".ascii \"<assembly xmlns=\\\"urn:schemas-microsoft-com:asm.v1\\\" manifestVersion=\\\"1.0\\\">\"\n"
    ".ascii \"<application><windowsSettings>\"\n"
    ".ascii \"<activeCodePage xmlns=\\\"http://schemas.microsoft.com/SMI/2019/WindowsSettings\\\">UTF-8</activeCodePage>\"\n"
    ".ascii \"<longPathAware xmlns=\\\"http://schemas.microsoft.com/SMI/2016/WindowsSettings\\\">true</longPathAware>\"\n"
    ".ascii \"</windowsSettings></application></assembly>\"\n"
    "luna_rsrc_end:\n"
    ".balign 4\n"
    ".text\n");
#else
static int luna_is_absolute(const char *path) { return path[0] == '/'; }
static size_t luna_root_length(const char *path) {
    (void)path;
    return 1;
}
#endif

/* Adds a traceback to the error message, like lua.c. */
static int traceback(lua_State *L) {
    lua_getfield(L, LUA_GLOBALSINDEX, "debug");
    lua_getfield(L, -1, "traceback");
    lua_pushvalue(L, 1);
    lua_pushinteger(L, 2);
    lua_call(L, 2, 1);
    return 1;
}

/* Yields that pass through pcall, xpcall and user coroutines
 * (internals/specs/std-async.md). Lua 5.1 cannot yield across pcall, so a task
 * of @std.async that waits inside one would fail. These replacements run a
 * protected call (or a user coroutine) as a coroutine of its own and pass
 * the yields marked with registry["luna.yield"].mark outward: to the
 * coroutine around (and so up to the scheduler), or, in the main thread,
 * to registry["luna.yield"].pump, which runs the event loop until the wait
 * is over. Outside coroutines pcall and xpcall are the native ones. Any
 * other yield behaves as it always did. */
static const char yield_lua[] =
    "local registry = ...\n"
    "local create, resume, yield = coroutine.create, coroutine.resume, coroutine.yield\n"
    "local status, running = coroutine.status, coroutine.running\n"
    "local select, unpack, error = select, unpack, error\n"
    "local traceback = debug and debug.traceback\n"
    "local state = {mark = {}, resume = resume}  -- resume: the native one, for the scheduler\n"
    "registry['luna.yield'] = state\n"
    "local MARK = state.mark\n"
    "local function pack(...) return {n = select('#', ...), ...} end\n"
    /* Resumes co with the arguments; while it yields a mark (it waits), or
     * any value when `all` (a protected call's yields belong to the coroutine
     * around it), passes the yield outward and resumes co with the answer. */
    "local function pass(co, all, ...)\n"
    "    local r = pack(resume(co, ...))\n"
    "    while r[1] and status(co) == 'suspended' and (all or r[2] == MARK) do\n"
    "        local back\n"
    "        if running() then\n"
    "            back = pack(yield(unpack(r, 2, r.n)))\n"
    "        else\n"
    "            local pump = state.pump\n"
    "            if not pump then error('a wait outside a task, and no event loop to run it', 0) end\n"
    "            back = pack(pump(unpack(r, 3, r.n)))\n"
    "        end\n"
    "        r = pack(resume(co, unpack(back, 1, back.n)))\n"
    "    end\n"
    "    return unpack(r, 1, r.n)\n"
    "end\n"
    /* pcall and xpcall must be Lua functions: a yield cannot cross a C
     * frame. The native ones keep their names, so tracebacks still say
     * "[C]: in function 'pcall'" (with one line of this chunk after it). The
     * protected function runs in a Lua closure: coroutine.create takes no C
     * function and no callable table. */
    "local native = {pcall = pcall, xpcall = xpcall}\n"
    /* A thread's cancellation (registry['luna.cancel'], in a thread's state
     * only) is an error that protected calls and coroutine.resume let
     * through: a pcall in the thread's loop cannot swallow it. */
    "local function through(...)\n"
    "    local cancel = registry['luna.cancel']\n"
    "    if cancel ~= nil and not (...) and select(2, ...) == cancel then error(cancel, 0) end\n"
    "    return ...\n"
    "end\n"
    /* Inside coroutines a protected call runs in a coroutine of its own.
     * They are pooled: one whose function returned yields DONE with the
     * results and waits there for the next call; one whose function failed
     * is dead and dropped. (Creating a coroutine per call cost a server
     * about a tenth of its requests.) */
    "local DONE, pool, pooled = {}, {}, 0\n"
    /* The call travels in a box the worker empties, so a pooled coroutine
     * keeps nothing of its last call alive. */
    "local function run(box)\n"
    "    local call = box[1]\n"
    "    box[1] = nil\n"
    "    return pack(call[1](unpack(call, 2, call.n)))\n"
    "end\n"
    "local function worker(...)\n"
    "    local box = {pack(...)}\n"
    "    while true do box[1] = pack(yield(DONE, run(box))) end\n"
    "end\n"
    "function pcall(f, ...)\n"
    "    if not running() then\n"
    "        local pcall = native.pcall\n"
    "        if registry['luna.cancel'] == nil then return pcall(f, ...) end\n"
    "        return through(pcall(f, ...))\n"
    "    end\n"
    "    local co = pool[pooled]\n"
    "    if co then pool[pooled] = nil pooled = pooled - 1 else co = create(worker) end\n"
    "    local r = pack(resume(co, f, ...))\n"
    "    while r[1] and status(co) == 'suspended' and r[2] ~= DONE do\n"
    "        local back\n"
    "        if running() then\n"
    "            back = pack(yield(unpack(r, 2, r.n)))\n"
    "        else\n"
    "            local pump = state.pump\n"
    "            if not pump then error('a wait outside a task, and no event loop to run it', 0) end\n"
    "            back = pack(pump(unpack(r, 3, r.n)))\n"
    "        end\n"
    "        r = pack(resume(co, unpack(back, 1, back.n)))\n"
    "    end\n"
    "    if r[1] and r[2] == DONE then\n"
    "        if pooled < 32 then pooled = pooled + 1 pool[pooled] = co end\n"
    "        local results = r[3]\n"
    "        return true, unpack(results, 1, results.n)\n"
    "    end\n"
    "    return through(unpack(r, 1, r.n))\n"
    "end\n"
    "function xpcall(f, handler)\n"
    "    local cancel = registry['luna.cancel']\n"
    "    if not running() then\n"
    "        local xpcall = native.xpcall\n"
    "        if cancel == nil then return xpcall(f, handler) end\n"
    "        return through(xpcall(f, function(e) if e == cancel then return e end return handler(e) end))\n"
    "    end\n"
    "    local co = create(function() return f() end)\n"
    "    local r = pack(pass(co, true))\n"
    "    if r[1] then return unpack(r, 1, r.n) end\n"
    "    if cancel ~= nil and r[2] == cancel then error(cancel, 0) end\n"
    /* The coroutine died where the error happened and keeps its stack: a
     * traceback is taken there. An error in the handler is reported as the
     * native xpcall does. */
    "    local h\n"
    "    if handler == traceback then\n"
    "        h = pack(native.pcall(traceback, co, r[2]))\n"
    "    else\n"
    "        h = pack(native.pcall(handler, r[2]))\n"
    "    end\n"
    "    if not h[1] then return false, 'error in error handling' end\n"
    "    return false, h[2]\n"
    "end\n"
    "function coroutine.resume(co, ...)\n"
    "    return through(pass(co, false, ...))\n"
    "end\n"
    "function coroutine.wrap(f)\n"
    "    local co = create(f)\n"
    "    return function(...)\n"
    "        local r = pack(pass(co, false, ...))\n"
    "        if not r[1] then error(r[2], 0) end\n"
    "        return unpack(r, 2, r.n)\n"
    "    end\n"
    "end\n";

static void install_yield_passthrough(lua_State *L) {
    if (luaL_loadbuffer(L, yield_lua, sizeof yield_lua - 1, "=luna.yield") != 0) {
        lua_pop(L, 1); /* a bug in the chunk: keep the native functions */
        return;
    }
    lua_pushvalue(L, LUA_REGISTRYINDEX);
    if (lua_pcall(L, 1, 0, 0) != 0)
        lua_pop(L, 1);
}

/* When the main chunk has returned (or failed): registry["luna.yield"].
 * on_exit, set by @std.async, decides what happens to the tasks still
 * alive (internals/specs/std-async.md). Its errors are reported, not raised. */
static void run_exit_hook(lua_State *L, int failed) {
    lua_getfield(L, LUA_REGISTRYINDEX, "luna.yield");
    if (!lua_istable(L, -1)) {
        lua_pop(L, 1);
        return;
    }
    lua_getfield(L, -1, "on_exit");
    lua_remove(L, -2);
    if (!lua_isfunction(L, -1)) {
        lua_pop(L, 1);
        return;
    }
    lua_pushboolean(L, failed);
    lua_pushcfunction(L, traceback);
    lua_insert(L, -3);
    if (lua_pcall(L, 1, 0, -3) != 0) {
        const char *message = lua_tostring(L, -1);
        fprintf(stderr, "luna: at exit: %s\n", message ? message : "(error without a message)");
        lua_pop(L, 1);
    }
    lua_pop(L, 1); /* traceback */
}

/* Loader of the std.X alias: delegates to require("@std.X") (name in the
 * upvalue), so both names return the same table. */
static int require_std_alias(lua_State *L) {
    lua_getglobal(L, "require");
    lua_pushvalue(L, lua_upvalueindex(1));
    lua_call(L, 1, 1);
    return 1;
}

/* For each @std.X in package.preload, registers std.X (internals/specs/std.md),
 * submodules too (@std.compress.gzip). What is internal to @std gets no
 * alias: the cores of mixed modules and their parts (@std.X.native,
 * @std.X.native.Y) and internal submodules (@std.X.internal.Y). The names
 * are collected first: adding keys during lua_next is not valid. */
/* "x.native", "x.native.y" or "x.internal.y". */
static int is_internal(const char *name) {
    const char *dot = strchr(name, '.');
    if (!dot)
        return 0;
    if (strncmp(dot, ".native", 7) == 0 && (dot[7] == 0 || dot[7] == '.'))
        return 1;
    return strncmp(dot, ".internal.", 10) == 0;
}

static void add_std_aliases(lua_State *L) {
    lua_getglobal(L, "package");
    lua_getfield(L, -1, "preload");
    lua_newtable(L);
    int count = 0;
    lua_pushnil(L);
    while (lua_next(L, -3) != 0) {
        lua_pop(L, 1);
        if (lua_type(L, -1) == LUA_TSTRING && strncmp(lua_tostring(L, -1), "@std.", 5) == 0 &&
            !is_internal(lua_tostring(L, -1) + 5)) {
            lua_pushvalue(L, -1);
            lua_rawseti(L, -3, ++count);
        }
    }
    for (int i = 1; i <= count; ++i) {
        lua_rawgeti(L, -1, i);
        lua_pushstring(L, lua_tostring(L, -1) + 1); /* "std.X" */
        lua_insert(L, -2);
        lua_pushcclosure(L, require_std_alias, 1);
        lua_setfield(L, -4, lua_tostring(L, -2));
        lua_pop(L, 1);
    }
    lua_pop(L, 3);
}

/* --- Source files with root-relative chunknames ------------------------------- */

char *luna_runtime_find_root(const char *dir) {
    size_t len = strlen(dir);
    char *current = malloc(len + sizeof("/Luna.toml"));
    if (!current)
        return NULL;
    memcpy(current, dir, len + 1);
    size_t floor = luna_root_length(current);
    for (;;) {
        struct stat info;
        size_t n = strlen(current);
        int at_root = n <= floor && (n == 1 || current[n - 1] == '/' || current[n - 1] == '\\' || current[n - 1] == ':');
        strcpy(current + n, at_root ? "Luna.toml" : "/Luna.toml");
        int found = stat(current, &info) == 0 && S_ISREG(info.st_mode);
        current[n] = '\0';
        if (found)
            return current;
        char *slash = strrchr(current, '/');
        if (!slash || at_root)
            break;
        if ((size_t)(slash - current) < floor)
            current[floor] = '\0'; /* the parent is the root: "/" or "C:/" */
        else
            *slash = '\0';
    }
    free(current);
    return NULL;
}

static const char *relative_to(const char *root, const char *path) {
    size_t n = strlen(root);
    if (n == 1 && root[0] == '/')
        return path[0] == '/' ? path + 1 : path;
    if (strncmp(path, root, n) == 0 && path[n] == '/')
        return path + n + 1;
    return path;
}

/* --- Load trace ------------------------------------------------------------------- */

static int trace_fd = -1;

static void trace_begin(void) {
    const char *file = getenv("LUNA_TRACE");
    if (file && *file)
        trace_fd = open(file, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
    /* Not for the programs this one starts. */
    unsetenv("LUNA_TRACE");
}

/* --- Reach ------------------------------------------------------------------------ */

/* What the tests choose by (internals/specs/test-selection.md): with LUNA_REACH=<dir> set,
 * luna keeps the set of what the process used (files loaded from disk, embedded Lua modules,
 * native modules) and appends it to <dir>/reach as one write at exit. Unlike LUNA_TRACE the
 * variable stays set: the programs this one starts record into the same directory (or the one
 * they were given). Only luna's own frontend records (it defines luna_mirror_valid): a built
 * program never reads the variable. Lines are "f<absolute path>", "m<module name>" (an
 * embedded Lua module) or "n<module name>" (a native one). */
static pthread_mutex_t reach_lock = PTHREAD_MUTEX_INITIALIZER;
static char *reach_dir;
static char **reach_table; /* open addressing; NULL = free */
static size_t reach_slots, reach_used;
static size_t reach_bytes;

static size_t reach_hash(const char *text) {
    size_t h = 5381;
    for (; *text; ++text)
        h = h * 33 + (unsigned char)*text;
    return h;
}

/* Adds `line` (copied) unless it is there. Under the lock. */
static void reach_insert(const char *line) {
    if (reach_used * 2 >= reach_slots) {
        size_t slots = reach_slots ? reach_slots * 2 : 512;
        char **table = calloc(slots, sizeof(char *));
        if (!table)
            return;
        for (size_t i = 0; i < reach_slots; ++i) {
            if (!reach_table[i])
                continue;
            size_t at = reach_hash(reach_table[i]) & (slots - 1);
            while (table[at])
                at = (at + 1) & (slots - 1);
            table[at] = reach_table[i];
        }
        free(reach_table);
        reach_table = table;
        reach_slots = slots;
    }
    size_t at = reach_hash(line) & (reach_slots - 1);
    while (reach_table[at]) {
        if (strcmp(reach_table[at], line) == 0)
            return;
        at = (at + 1) & (reach_slots - 1);
    }
    char *copy = strdup(line);
    if (!copy)
        return;
    reach_table[at] = copy;
    ++reach_used;
    reach_bytes += strlen(copy) + 1;
}

static void reach_add(char kind, const char *name) {
    if (!reach_dir)
        return;
    size_t size = strlen(name);
    char *line = malloc(size + 2);
    if (!line)
        return;
    line[0] = kind;
    memcpy(line + 1, name, size + 1);
    pthread_mutex_lock(&reach_lock);
    reach_insert(line);
    pthread_mutex_unlock(&reach_lock);
    free(line);
}

void luna_runtime_reach_module(const char *name) {
    reach_add('m', name);
}

void luna_runtime_reach_native(const char *name) {
    reach_add('n', name);
}

/* The module a command line starts from: `luna.cmd.<command>` for a command, the module of the flag
 * that is a command in disguise (`--explain`, `--llms`, `--tour`, `-e`, `-`), and the app itself
 * (luna.cmd) for everything its definition holds: `version`, the drop-in tools (their names are not
 * modules), other flags, no argument. */
static const char *reach_root(const char *command) {
    static _Thread_local char name[128];
    static const struct {
        const char *argument, *module;
    } flags[] = {
        {"--explain", "luna.cmd.explain"}, {"--llms", "luna.cmd.llms"}, {"--tour", "luna.cmd.tour"},
        {"-e", "luna.cmd.inline"},         {"-", "luna.cmd.inline"},
    };
    static const char *const apps[] = {"version", "cc", "c++", "ar", "ranlib", "objcopy", "strip", "nm", "readelf"};
    if (!command || !command[0] || strlen(command) >= 100)
        return "luna.cmd";
    for (size_t i = 0; i < sizeof(flags) / sizeof(flags[0]); ++i) {
        size_t size = strlen(flags[i].argument);
        if (strcmp(command, flags[i].argument) == 0 ||
            (flags[i].argument[1] == '-' && strncmp(command, flags[i].argument, size) == 0 && command[size] == '='))
            return flags[i].module;
    }
    if (command[0] == '-')
        return "luna.cmd";
    for (size_t i = 0; i < sizeof(apps) / sizeof(apps[0]); ++i)
        if (strcmp(command, apps[i]) == 0)
            return "luna.cmd";
    snprintf(name, sizeof(name), "luna.cmd.%s", command);
    return name;
}

/* Forgets what the process used so far, except which module required which (the "e" lines): luna's
 * command line starts by loading every command and what they need, which says nothing of the
 * program or the test it then runs, but the edges say what each command needs. `command` (argv[1]
 * when it names one) is what runs now: it is where the reach of the process starts. */
void luna_runtime_reach_reset(const char *command) {
    if (!reach_dir)
        return;
    pthread_mutex_lock(&reach_lock);
    char **old = reach_table;
    size_t slots = reach_slots;
    reach_table = NULL;
    reach_slots = reach_used = reach_bytes = 0;
    for (size_t i = 0; i < slots; ++i) {
        if (!old[i])
            continue;
        if (old[i][0] == 'e') {
            /* moved, not copied: put the line back into a fresh table */
            char *line = old[i];
            reach_insert(line);
            free(line);
        } else {
            free(old[i]);
        }
    }
    free(old);
    pthread_mutex_unlock(&reach_lock);
    luna_runtime_reach_module(reach_root(command));
}

/* The modules being loaded by require, innermost last: what a module requires is its edge. */
#define REACH_DEPTH 64
#define REACH_NAME 192
static _Thread_local char reach_stack[REACH_DEPTH][REACH_NAME];
static _Thread_local int reach_depth;

static void reach_edge(const char *parent, const char *child) {
    size_t a = strlen(parent), b = strlen(child);
    char *line = malloc(a + b + 3);
    if (!line)
        return;
    line[0] = 'e';
    memcpy(line + 1, parent, a);
    line[a + 1] = ' ';
    memcpy(line + a + 2, child, b + 1);
    pthread_mutex_lock(&reach_lock);
    reach_insert(line);
    pthread_mutex_unlock(&reach_lock);
    free(line);
}

/* require, recording what it is asked for (also when the module is already loaded: what a program
 * uses is what it requires, not only what it was first to load) and by whom. The original is the
 * upvalue. */
static int reach_require(lua_State *L) {
    int top = lua_gettop(L);
    const char *name = lua_type(L, 1) == LUA_TSTRING ? lua_tostring(L, 1) : NULL;
    char full[REACH_NAME];
    int pushed = 0;
    full[0] = '\0';
    if (name && strlen(name) < REACH_NAME - 2) {
        if (strncmp(name, "@std.", 5) == 0 || strncmp(name, "luna.", 5) == 0)
            snprintf(full, sizeof(full), "%s", name);
        else if (strncmp(name, "std.", 4) == 0)
            snprintf(full, sizeof(full), "@%s", name);
    }
    if (full[0]) {
        luna_runtime_reach_module(full);
        if (reach_depth > 0 && reach_depth <= REACH_DEPTH)
            reach_edge(reach_stack[reach_depth - 1], full);
        if (reach_depth < REACH_DEPTH)
            memcpy(reach_stack[reach_depth], full, strlen(full) + 1);
        ++reach_depth;
        pushed = 1;
    }
    lua_pushvalue(L, lua_upvalueindex(1));
    lua_insert(L, 1);
    int status = lua_pcall(L, top, LUA_MULTRET, 0);
    if (pushed)
        --reach_depth;
    if (status != 0)
        return lua_error(L);
    return lua_gettop(L);
}

/* Installed in every state of a recording process. */
static void reach_hook(lua_State *L) {
    if (!reach_dir)
        return;
    lua_getglobal(L, "require");
    lua_pushcclosure(L, reach_require, 1);
    lua_setglobal(L, "require");
}

/* mkdir -p: the directory of a test file's record is made by the first process that writes in
 * it, before the directories above it exist. */
static void reach_mkdirs(const char *path) {
    char *copy = strdup(path);
    if (!copy)
        return;
    for (char *at = copy + 1; *at; ++at) {
        if (*at != '/')
            continue;
        *at = '\0';
        (void)mkdir(copy, 0700);
        *at = '/';
    }
    (void)mkdir(copy, 0700);
    free(copy);
}

/* One append per process, at exit (also after an error: exit runs it). */
static void reach_flush(void) {
    if (!reach_dir || reach_used == 0)
        return;
    char *buffer = malloc(reach_bytes);
    if (!buffer)
        return;
    size_t at = 0;
    for (size_t i = 0; i < reach_slots; ++i) {
        if (!reach_table[i])
            continue;
        size_t size = strlen(reach_table[i]);
        memcpy(buffer + at, reach_table[i], size);
        buffer[at + size] = '\n';
        at += size + 1;
    }
    size_t size = strlen(reach_dir);
    char *file = malloc(size + sizeof("/reach"));
    if (file) {
        memcpy(file, reach_dir, size);
        strcpy(file + size, "/reach");
        int fd = open(file, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
        if (fd < 0 && errno == ENOENT) {
            reach_mkdirs(reach_dir);
            fd = open(file, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
        }
        if (fd >= 0) {
            /* A single write: with O_APPEND, the processes' sets never interleave. */
            ssize_t written = write(fd, buffer, at);
            (void)written;
            close(fd);
        }
        free(file);
    }
    free(buffer);
}

/* Defined by luna's frontend (src/core/compiler.c); a built program does not have it. */
extern int luna_mirror_valid(const char *root) __attribute__((weak));

static void reach_begin(void) {
    const char *dir = getenv("LUNA_REACH");
    if (!luna_mirror_valid || !dir || !*dir || reach_dir)
        return;
    reach_dir = strdup(dir);
    if (reach_dir)
        atexit(reach_flush);
}

void luna_runtime_trace(const char *path) {
    if (trace_fd < 0 && !reach_dir)
        return;
    char *absolute = luna_is_absolute(path) ? NULL : realpath(path, NULL);
    const char *name = absolute ? absolute : path;
    reach_add('f', name);
    if (trace_fd >= 0) {
        size_t size = strlen(name);
        char *line = malloc(size + 2);
        if (line) {
            memcpy(line, name, size);
            line[size] = '\n';
            /* One write per line: with O_APPEND, lines never interleave. */
            ssize_t written = write(trace_fd, line, size + 1);
            (void)written;
            free(line);
        }
    }
    free(absolute);
}

int luna_runtime_load_file(lua_State *L, const char *root, const char *path) {
    luna_runtime_trace(path); /* watched even if it fails to load: fixing it reruns */
    FILE *file = fopen(path, "rb");
    if (!file) {
        lua_pushfstring(L, "cannot open %s: %s", path, strerror(errno));
        return LUA_ERRFILE;
    }
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    char chunk[LUAL_BUFFERSIZE];
    size_t n;
    while ((n = fread(chunk, 1, sizeof(chunk), file)) > 0)
        luaL_addlstring(&b, chunk, n);
    int error = ferror(file);
    fclose(file);
    luaL_pushresult(&b);
    if (error) {
        lua_pop(L, 1);
        lua_pushfstring(L, "cannot read %s", path);
        return LUA_ERRFILE;
    }
    size_t size;
    const char *text = lua_tolstring(L, -1, &size);
    /* Like luaL_loadfile: a first line starting with '#' (a shebang) is
     * skipped, keeping its newline so line numbers do not move. */
    const char *start = text;
    if (size > 0 && text[0] == '#')
        while (start < text + size && *start != '\n')
            ++start;
    lua_pushfstring(L, "@%s", relative_to(root, path));
    int status = luaL_loadbuffer(L, start, (size_t)(text + size - start), lua_tostring(L, -1));
    lua_remove(L, -2); /* chunkname */
    lua_remove(L, -2); /* text */
    return status;
}

/* package.loaders[2] replacement: the standard Lua searcher, but loading
 * with root-relative chunknames (root in the upvalue). */
static int search_module(lua_State *L) {
    const char *name = luaL_checkstring(L, 1);
    const char *root = lua_tostring(L, lua_upvalueindex(1));
    lua_getglobal(L, "package");
    lua_getfield(L, -1, "path");
    const char *path = lua_tostring(L, -1);
    if (!path)
        return luaL_error(L, "package.path must be a string");
    const char *module = luaL_gsub(L, name, ".", "/");
    lua_pushliteral(L, ""); /* the "no file" message */
    const char *template = path;
    while (*template) {
        const char *end = strchr(template, ';');
        size_t len = end ? (size_t)(end - template) : strlen(template);
        if (len > 0) {
            lua_pushlstring(L, template, len);
            const char *file = luaL_gsub(L, lua_tostring(L, -1), "?", module);
            FILE *probe = fopen(file, "rb");
            if (probe) {
                fclose(probe);
                if (luna_runtime_load_file(L, root, file) != 0)
                    return luaL_error(L, "error loading module '%s' from file '%s':\n\t%s", name, file,
                                      lua_tostring(L, -1));
                return 1;
            }
            lua_pushfstring(L, "\n\tno file '%s'", file);
            lua_remove(L, -2); /* file */
            lua_remove(L, -2); /* template */
            lua_concat(L, 2);
        }
        template += len + (end ? 1 : 0);
        if (!end)
            break;
    }
    return 1;
}

/* The search templates of a project's locked dependencies
 * (internals/specs/dependencies.md): `.luna/deps/path` holds one per line, relative to the
 * root, written by luna add / tidy and by any fetch. Pushes them as
 * ";<root>/<line>" pieces in one string ("" when there are none). */
/* Defined by luna's frontend (src/core/compiler.c); a built program does not have it. */
extern int luna_mirror_valid(const char *root) __attribute__((weak));

static void push_dependency_templates(lua_State *L, const char *root) {
    size_t n = strlen(root);
    char *file = malloc(n + sizeof("/.luna/deps/path"));
    if (!file) {
        lua_pushliteral(L, "");
        return;
    }
    memcpy(file, root, n);
    strcpy(file + n, (n == 1 && root[0] == '/') ? ".luna/deps/path" : "/.luna/deps/path");
    /* only a mirror that luna itself wrote for this Luna.lock is a source of modules (D34, D37): the
     * stamp is checked here, so no caller (run, test children, doc tests, threads) can forget. A
     * program without luna's frontend (a binary) has no such check and no templates. */
    FILE *f = (luna_mirror_valid && luna_mirror_valid(root)) ? fopen(file, "rb") : NULL;
    free(file);
    luaL_Buffer buffer;
    luaL_buffinit(L, &buffer);
    if (f) {
        char line[4096];
        while (fgets(line, sizeof line, f)) {
            size_t len = strlen(line);
            while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r'))
                line[--len] = '\0';
            if (len == 0 || strchr(line, ';') || line[0] == '/' || luna_path_has_parent(line))
                continue;
            luaL_addchar(&buffer, ';');
            luaL_addstring(&buffer, root);
            if (!(n == 1 && root[0] == '/'))
                luaL_addchar(&buffer, '/');
            luaL_addstring(&buffer, line);
        }
        fclose(f);
    }
    luaL_pushresult(&buffer);
}

void luna_runtime_use_root(lua_State *L, const char *root, const char *dir) {
    lua_getglobal(L, "package");
    lua_pushfstring(L, "%s/?.lua;%s/lib/?.lua", dir, dir);
    push_dependency_templates(L, root);
    lua_concat(L, 2);
    lua_setfield(L, -2, "path");
    lua_pushliteral(L, "");
    lua_setfield(L, -2, "cpath");
    lua_getfield(L, -1, "loaders");
    lua_pushstring(L, root);
    lua_pushcclosure(L, search_module, 1);
    lua_rawseti(L, -2, 2);
    lua_pop(L, 2);
    lua_pushstring(L, root);
    lua_setfield(L, LUA_REGISTRYINDEX, LUNA_ROOT_REGISTRY_KEY);
}

/* --- States for threads (@std.async) ------------------------------------------ */

/* The program's preload, for the states of its threads. */
static luna_preload_fn program_preload;

/* A state for a thread, set up as the program's state `from` is: the
 * standard libs, the yield pass-through, the same preload and std.X
 * aliases, package.path and cpath, and the root (module search with
 * root-relative chunknames); registry["luna.thread"] marks it. NULL when
 * out of memory. Called by the thread that owns `from`. */
static const struct luna_state_factory thread_states;

/* Sets the new state up (called protected: out of memory is an error, not
 * a panic). */
static int setup_thread_state(lua_State *L) {
    lua_State *from = (lua_State *)lua_touserdata(L, 1);
    lua_settop(L, 0);
    luaL_openlibs(L);
    reach_hook(L);
    install_yield_passthrough(L);
    if (program_preload)
        program_preload(L);
    add_std_aliases(L);
    lua_getglobal(from, "package");
    lua_getglobal(L, "package");
    static const char *const fields[] = {"path", "cpath"};
    for (int i = 0; i < 2; ++i) {
        lua_getfield(from, -1, fields[i]);
        if (lua_isstring(from, -1)) {
            lua_pushstring(L, lua_tostring(from, -1));
            lua_setfield(L, -2, fields[i]);
        }
        lua_pop(from, 1);
    }
    lua_getfield(from, LUA_REGISTRYINDEX, LUNA_ROOT_REGISTRY_KEY);
    if (lua_isstring(from, -1)) {
        lua_getfield(L, -1, "loaders");
        lua_pushstring(L, lua_tostring(from, -1));
        lua_pushcclosure(L, search_module, 1);
        lua_rawseti(L, -2, 2);
        lua_pop(L, 1);
        lua_pushstring(L, lua_tostring(from, -1));
        lua_setfield(L, LUA_REGISTRYINDEX, LUNA_ROOT_REGISTRY_KEY);
    }
    lua_pop(from, 2);
    lua_pop(L, 1);
    /* Modules that are the program's alone (signals) look at it. */
    lua_pushboolean(L, 1);
    lua_setfield(L, LUA_REGISTRYINDEX, "luna.thread");
    /* A thread starts threads of its own. */
    lua_pushlightuserdata(L, (void *)&thread_states);
    lua_setfield(L, LUA_REGISTRYINDEX, LUNA_STATE_FACTORY_KEY);
    return 0;
}

static lua_State *new_thread_state(lua_State *from) {
    lua_State *L = luaL_newstate();
    if (!L)
        return NULL;
    if (lua_cpcall(L, setup_thread_state, from) != 0) {
        lua_close(L);
        return NULL;
    }
    return L;
}

static const struct luna_state_factory thread_states = {new_thread_state};

static luna_error_reporter error_reporter;

void luna_runtime_set_reporter(luna_error_reporter reporter) {
    error_reporter = reporter;
}

int luna_runtime_main(const char *progname, int argc, const char **argv,
                      luna_preload_fn preload, luna_load_fn load, void *data) {
#ifdef _WIN32
    /* Bytes are bytes: no CRLF translation on files, standard streams or pipes. */
    _set_fmode(_O_BINARY);
    _setmode(0, _O_BINARY);
    _setmode(1, _O_BINARY);
    _setmode(2, _O_BINARY);
    SetConsoleOutputCP(CP_UTF8);
#endif
    trace_begin();
    reach_begin();
    lua_State *L = luaL_newstate();
    if (!L) {
        fprintf(stderr, "%s: out of memory for the Lua state\n", progname);
        return 1;
    }
    luaL_openlibs(L);
    reach_hook(L);
    install_yield_passthrough(L);
    program_preload = preload;
    if (preload)
        preload(L);
    add_std_aliases(L);
    lua_pushlightuserdata(L, (void *)&thread_states);
    lua_setfield(L, LUA_REGISTRYINDEX, LUNA_STATE_FACTORY_KEY);

    lua_createtable(L, argc - 1, 1);
    for (int i = 0; i < argc; ++i) {
        lua_pushstring(L, argv[i]);
        lua_rawseti(L, -2, i);
    }
    lua_setglobal(L, "arg");

    lua_pushcfunction(L, traceback);
    int status = load(L, data);
    int while_loading = status != 0;
    if (status == 0) {
        /* The arguments are the chunk's `...`: room for them first (a Lua
         * state starts with LUA_MINSTACK slots), as lua.c does. */
        if (!lua_checkstack(L, argc + LUA_MINSTACK)) {
            lua_pop(L, 1);
            lua_pushliteral(L, "too many arguments to script");
            status = LUA_ERRRUN;
        } else {
            for (int i = 1; i < argc; ++i)
                lua_pushstring(L, argv[i]);
            status = lua_pcall(L, argc - 1, 0, 1);
        }
    }
    if (status != 0) {
        const char *message = lua_tostring(L, -1);
        if (!message)
            message = "(error without a message)";
        lua_getfield(L, LUA_REGISTRYINDEX, LUNA_ROOT_REGISTRY_KEY);
        const char *root = lua_tostring(L, -1);
        if (!error_reporter || !error_reporter(progname, message, while_loading, root))
            fprintf(stderr, "%s: %s\n", progname, message);
        lua_pop(L, 2);
    }
    run_exit_hook(L, status != 0);
    lua_close(L);
    return status == 0 ? 0 : 1;
}

/* The binary's modules: luna_runtime_bundle_main sets them before starting
 * (the preload callback receives no data). */
static const struct luna_bundle_module *bundle_modules;
static size_t bundle_count;
static const struct luna_bundle_native *bundle_natives;
static size_t bundle_native_count;
static const struct luna_bundle_embed *bundle_embeds;
static size_t bundle_embed_count;

/* package.preload loader: like `luna run`, it runs the chunk with the
 * module name as argument and returns its result. */
static int require_bundled(lua_State *L) {
    const struct luna_bundle_module *m = (const struct luna_bundle_module *)lua_touserdata(L, lua_upvalueindex(1));
    if (luaL_loadbuffer(L, (const char *)m->bytecode, m->size, m->chunkname) != 0)
        return lua_error(L);
    lua_pushstring(L, m->name);
    lua_call(L, 1, 1);
    return 1;
}

static void preload_bundle(lua_State *L) {
    lua_getglobal(L, "package");
    lua_pushliteral(L, "");
    lua_setfield(L, -2, "path");
    lua_pushliteral(L, "");
    lua_setfield(L, -2, "cpath");
    lua_getfield(L, -1, "preload");
    for (size_t i = 0; i < bundle_count; ++i) {
        lua_pushlightuserdata(L, (void *)&bundle_modules[i]);
        lua_pushcclosure(L, require_bundled, 1);
        lua_setfield(L, -2, bundle_modules[i].name);
    }
    for (size_t i = 0; i < bundle_native_count; ++i) {
        lua_pushcfunction(L, bundle_natives[i].open);
        lua_setfield(L, -2, bundle_natives[i].name);
    }
    lua_pop(L, 2);
    lua_pushlightuserdata(L, (void *)bundle_embeds);
    lua_setfield(L, LUA_REGISTRYINDEX, LUNA_EMBED_REGISTRY_KEY);
    lua_pushinteger(L, (lua_Integer)bundle_embed_count);
    lua_setfield(L, LUA_REGISTRYINDEX, LUNA_EMBED_REGISTRY_KEY ".count");
}

static int load_entry(lua_State *L, void *data) {
    const struct luna_bundle_module *entry = (const struct luna_bundle_module *)data;
    return luaL_loadbuffer(L, (const char *)entry->bytecode, entry->size, entry->chunkname);
}

int luna_runtime_bundle_main(int argc, const char **argv,
                             const struct luna_bundle_module *entry,
                             const struct luna_bundle_module *modules, size_t count,
                             const struct luna_bundle_native *natives, size_t native_count,
                             const struct luna_bundle_embed *embeds, size_t embed_count) {
    bundle_modules = modules;
    bundle_count = count;
    bundle_natives = natives;
    bundle_native_count = native_count;
    bundle_embeds = embeds;
    bundle_embed_count = embed_count;
    const char *slash = strrchr(argv[0], '/');
#ifdef _WIN32
    const char *backslash = strrchr(argv[0], '\\');
    if (backslash > slash)
        slash = backslash;
#endif
    const char *progname = slash ? slash + 1 : argv[0];
    return luna_runtime_main(progname, argc, argv, preload_bundle, load_entry, (void *)entry);
}
