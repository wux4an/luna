/*
 *  ________________________________________
 * / luna/src/core/compiler.c               \
 * |                                        |
 * | luna.internal: native helpers for luna |
 * | build                                  |
 * |                                        |
 * | License: MPL 2.0                       |
 * |                                        |
 * \ Copyright (c) 2026 wux4an              /
 *  ----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "core/compiler.h"

#include "core/embedded.h"
#include "core/sha256.h"
#include "std/embed/match.h"
#include "luna_backend.h"
#include "runtime/runtime.h"

#include "lauxlib.h"

/* Internal headers of Lua 5.1.5: used only here, to walk the compiled
 * function (Proto) and find the requires. lstate.h defines GCObject,
 * which the svalue macro needs (clangd marks it as unused). */
#include "lobject.h"
#include "lopcodes.h"
#include "lstate.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

static const char *string_constant(const Proto *p, int index) {
    const TValue *k = &p->k[index];
    return ttisstring(k) ? svalue(k) : NULL;
}

/* A literal require always compiles to
 *   GETGLOBAL A "require" ; LOADK A+1 "<m>" ; CALL|TAILCALL A 2
 * (require "m", require 'm', require [[m]] and require("m") are identical).
 * Returns the module name, or NULL if the use is not static. */
static const char *literal_argument(const Proto *p, int pc) {
    if (pc + 2 >= p->sizecode)
        return NULL;
    int a = GETARG_A(p->code[pc]);
    Instruction load = p->code[pc + 1];
    Instruction call = p->code[pc + 2];
    if (GET_OPCODE(load) != OP_LOADK || GETARG_A(load) != a + 1)
        return NULL;
    OpCode op = GET_OPCODE(call);
    if ((op != OP_CALL && op != OP_TAILCALL) || GETARG_A(call) != a || GETARG_B(call) != 2)
        return NULL;
    return string_constant(p, GETARG_Bx(load));
}

static void append(lua_State *L, int list, const char *name, int line) {
    lua_createtable(L, 0, 2);
    if (name) {
        lua_pushstring(L, name);
        lua_setfield(L, -2, "name");
    }
    lua_pushinteger(L, line);
    lua_setfield(L, -2, "line");
    lua_rawseti(L, list, (int)lua_objlen(L, list) + 1);
}

/* Every read of the global `require` is either a literal require or a
 * dynamic use (require(x), pcall(require, ...), local r = require). */
static void scan(lua_State *L, const Proto *p, int requires, int dynamic) {
    for (int pc = 0; pc < p->sizecode; ++pc) {
        Instruction i = p->code[pc];
        if (GET_OPCODE(i) != OP_GETGLOBAL)
            continue;
        const char *global = string_constant(p, GETARG_Bx(i));
        if (!global || strcmp(global, "require") != 0)
            continue;
        int line = p->lineinfo ? p->lineinfo[pc] : 0;
        const char *name = literal_argument(p, pc);
        append(L, name ? requires : dynamic, name, line);
    }
    for (int j = 0; j < p->sizep; ++j)
        scan(L, p->p[j], requires, dynamic);
}

/* --- @std.embed declarations (docs/specs/std-embed.md) ---------------------
 * The value of a literal require("@std.embed") is followed from register to
 * register (MOVE), into nested closures (upvalues) and until it is
 * overwritten. On it, `.files(...)` / `.file(...)` with only LOADK string
 * arguments is a declaration; any other call of those two is an error. */

#define MAX_REGISTERS 256

/* GETGLOBAL "require" ; LOADK "@std.embed"|"std.embed" ; CALL with one result. */
static int embed_require(const Proto *p, int pc) {
    const char *name = literal_argument(p, pc);
    if (!name || (strcmp(name, "@std.embed") != 0 && strcmp(name, "std.embed") != 0))
        return 0;
    Instruction call = p->code[pc + 2];
    return GET_OPCODE(call) == OP_CALL && GETARG_C(call) == 2;
}

static void embed_error(lua_State *L, int errors, int line, const char *message) {
    lua_createtable(L, 0, 2);
    lua_pushinteger(L, line);
    lua_setfield(L, -2, "line");
    lua_pushstring(L, message);
    lua_setfield(L, -2, "message");
    lua_rawseti(L, errors, (int)lua_objlen(L, errors) + 1);
}

/* The GETTABLE/SELF at pc reads `kind` ("files"|"file") from the module. */
static void embed_declaration(lua_State *L, const Proto *p, int pc, const char *kind,
                              int embeds, int errors) {
    Instruction i = p->code[pc];
    int line = p->lineinfo ? p->lineinfo[pc] : 0;
    int single = strcmp(kind, "file") == 0;
    if (GET_OPCODE(i) == OP_SELF) {
        lua_pushfstring(L, "use embed.%s(...), not embed:%s(...)", kind, kind);
        embed_error(L, errors, line, lua_tostring(L, -1));
        lua_pop(L, 1);
        return;
    }
    int a = GETARG_A(i), n = 0, j = pc + 1;
    while (j < p->sizecode && GET_OPCODE(p->code[j]) == OP_LOADK && GETARG_A(p->code[j]) == a + 1 + n &&
           string_constant(p, GETARG_Bx(p->code[j])))
        ++n, ++j;
    int literal = n >= 1 && j < p->sizecode &&
                  (GET_OPCODE(p->code[j]) == OP_CALL || GET_OPCODE(p->code[j]) == OP_TAILCALL) &&
                  GETARG_A(p->code[j]) == a && GETARG_B(p->code[j]) == n + 1;
    if (!literal || (single && n != 1)) {
        embed_error(L, errors, line, single ? "embed.file needs exactly one literal string argument"
                                            : "embed.files needs literal string arguments");
        return;
    }
    lua_createtable(L, 0, 3);
    lua_pushinteger(L, line);
    lua_setfield(L, -2, "line");
    lua_pushstring(L, kind);
    lua_setfield(L, -2, "kind");
    lua_createtable(L, n, 0);
    for (int k = 0; k < n; ++k) {
        lua_pushstring(L, string_constant(p, GETARG_Bx(p->code[pc + 1 + k])));
        lua_rawseti(L, -2, k + 1);
    }
    lua_setfield(L, -2, "patterns");
    lua_rawseti(L, embeds, (int)lua_objlen(L, embeds) + 1);
}

static void clear(unsigned char *reg, int from, int to) {
    for (int r = from; r <= to && r < MAX_REGISTERS; ++r)
        reg[r] = 0;
}

/* up: which upvalues of p hold the module (NULL for the main chunk). */
static void scan_embed(lua_State *L, const Proto *p, const unsigned char *up, int embeds, int errors) {
    unsigned char reg[MAX_REGISTERS] = {0};
    for (int pc = 0; pc < p->sizecode; ++pc) {
        Instruction i = p->code[pc];
        OpCode op = GET_OPCODE(i);
        int a = GETARG_A(i);
        if (op == OP_GETGLOBAL && embed_require(p, pc)) {
            clear(reg, a, MAX_REGISTERS - 1);
            reg[a] = 1;
            pc += 2;
            continue;
        }
        if (op == OP_GETUPVAL) {
            reg[a] = up && up[GETARG_B(i)];
            continue;
        }
        if (op == OP_MOVE) {
            reg[a] = reg[GETARG_B(i)];
            continue;
        }
        if ((op == OP_GETTABLE || op == OP_SELF) && reg[GETARG_B(i)] && ISK(GETARG_C(i))) {
            const char *key = string_constant(p, INDEXK(GETARG_C(i)));
            if (key && (strcmp(key, "files") == 0 || strcmp(key, "file") == 0))
                embed_declaration(L, p, pc, key, embeds, errors);
        }
        if (op == OP_CLOSURE) {
            const Proto *child = p->p[GETARG_Bx(i)];
            unsigned char captured[MAX_REGISTERS] = {0};
            for (int k = 0; k < child->nups && pc + 1 + k < p->sizecode; ++k) {
                Instruction u = p->code[pc + 1 + k];
                captured[k] = GET_OPCODE(u) == OP_MOVE ? reg[GETARG_B(u)] : (up && up[GETARG_B(u)]);
            }
            scan_embed(L, child, captured, embeds, errors);
            reg[a] = 0;
            pc += child->nups;
            continue;
        }
        if (op == OP_CALL || op == OP_TAILCALL)
            clear(reg, a, MAX_REGISTERS - 1);
        else if (op == OP_LOADNIL)
            clear(reg, a, GETARG_B(i));
        else if (op == OP_VARARG)
            clear(reg, a, GETARG_B(i) ? a + GETARG_B(i) - 2 : MAX_REGISTERS - 1);
        else if (op == OP_TFORLOOP)
            clear(reg, a + 3, a + 2 + GETARG_C(i));
        else if (op == OP_SELF)
            clear(reg, a, a + 1);
        else if (testAMode(op))
            reg[a] = 0;
    }
}

static int write_chunk(lua_State *L, const void *data, size_t size, void *buffer) {
    (void)L;
    luaL_addlstring((luaL_Buffer *)buffer, (const char *)data, size);
    return 0;
}

/* compile(source, chunkname) -> {bytecode, requires, dynamic, embeds, embed_errors}
 *                              | nil, error
 * The bytecode keeps the debug information (lines and names) so that
 * tracebacks from binaries are useful. */
static int compile(lua_State *L) {
    size_t size;
    const char *source = luaL_checklstring(L, 1, &size);
    const char *chunkname = luaL_checkstring(L, 2);
    if (luaL_loadbuffer(L, source, size, chunkname) != 0) {
        lua_pushnil(L);
        lua_insert(L, -2);
        return 2;
    }
    int function = lua_gettop(L);

    lua_createtable(L, 0, 3);
    int result = lua_gettop(L);

    lua_pushvalue(L, function);
    luaL_Buffer buffer;
    luaL_buffinit(L, &buffer);
    lua_dump(L, write_chunk, &buffer);
    luaL_pushresult(&buffer);
    lua_setfield(L, result, "bytecode");
    lua_pop(L, 1);

    lua_newtable(L);
    int requires = lua_gettop(L);
    lua_newtable(L);
    int dynamic = lua_gettop(L);
    const Closure *closure = (const Closure *)lua_topointer(L, function);
    scan(L, closure->l.p, requires, dynamic);
    lua_setfield(L, result, "dynamic");
    lua_setfield(L, result, "requires");

    lua_newtable(L);
    int embeds = lua_gettop(L);
    lua_newtable(L);
    int errors = lua_gettop(L);
    scan_embed(L, closure->l.p, NULL, embeds, errors);
    lua_setfield(L, result, "embed_errors");
    lua_setfield(L, result, "embeds");
    return 1;
}

/* nil, "<what>: <strerror(errno)>" */
static int fail_errno(lua_State *L, const char *what) {
    int saved = errno;
    lua_pushnil(L);
    lua_pushfstring(L, "%s: %s", what, strerror(saved));
    return 2;
}

/* sha256(data) -> lowercase hex */
static int sha256(lua_State *L) {
    size_t size;
    const char *data = luaL_checklstring(L, 1, &size);
    unsigned char digest[32];
    luna_sha256(data, size, digest);
    char hex[64];
    for (int i = 0; i < 32; ++i) {
        hex[2 * i] = "0123456789abcdef"[digest[i] >> 4];
        hex[2 * i + 1] = "0123456789abcdef"[digest[i] & 15];
    }
    lua_pushlstring(L, hex, sizeof(hex));
    return 1;
}

/* stat(path) -> {type = "file"|"directory"|"other", size, mtime} | nil */
static int stat_path(lua_State *L) {
    struct stat info;
    if (stat(luaL_checkstring(L, 1), &info) != 0) {
        lua_pushnil(L);
        return 1;
    }
    lua_createtable(L, 0, 3);
    lua_pushstring(L, S_ISREG(info.st_mode) ? "file" : S_ISDIR(info.st_mode) ? "directory" : "other");
    lua_setfield(L, -2, "type");
    lua_pushnumber(L, (lua_Number)info.st_size);
    lua_setfield(L, -2, "size");
    lua_pushnumber(L, (lua_Number)info.st_mtime);
    lua_setfield(L, -2, "mtime");
    return 1;
}

/* mkdir_p(path) -> true | nil, error. Idempotent. */
static int mkdir_p(lua_State *L) {
    size_t size;
    const char *path = luaL_checklstring(L, 1, &size);
    /* Own copy: Lua strings are interned and must not be modified. */
    char *copy = (char *)malloc(size + 1);
    if (!copy)
        return luaL_error(L, "out of memory");
    memcpy(copy, path, size + 1);
    for (char *p = copy + 1; ; ++p) {
        if (*p != '/' && *p != '\0')
            continue;
        char saved = *p;
        *p = '\0';
        if (mkdir(copy, 0755) != 0 && errno != EEXIST) {
            int result = fail_errno(L, copy);
            free(copy);
            return result;
        }
        *p = saved;
        if (saved == '\0')
            break;
    }
    free(copy);
    struct stat info;
    if (stat(path, &info) != 0 || !S_ISDIR(info.st_mode)) {
        lua_pushnil(L);
        lua_pushfstring(L, "%s: not a directory", path);
        return 2;
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* list(dir) -> {names, unordered, without . and ..} | nil, error */
static int list(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    DIR *dir = opendir(path);
    if (!dir)
        return fail_errno(L, path);
    lua_newtable(L);
    int count = 0;
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
            continue;
        lua_pushstring(L, entry->d_name);
        lua_rawseti(L, -2, ++count);
    }
    closedir(dir);
    return 1;
}

static int online_cpus(void) {
    long cpus = sysconf(_SC_NPROCESSORS_ONLN);
    return cpus > 0 ? (int)cpus : 1;
}

/* run({{args...}, ...}, [max]) -> true | nil, index, code
 * Runs `luna <args...>` for each job, up to `max` at a time (default: the
 * cores). After the first failure it starts no more jobs, but waits for the
 * running ones. Each job inherits stdout/stderr, so its diagnostics show as is.
 * The arguments are validated before anything is started. */
static int run(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    int max = (int)luaL_optinteger(L, 2, online_cpus());
    luaL_argcheck(L, max > 0, 2, "must be greater than 0");
    int jobs = (int)lua_objlen(L, 1);
    size_t longest = 0;
    for (int i = 1; i <= jobs; ++i) {
        lua_rawgeti(L, 1, i);
        luaL_argcheck(L, lua_istable(L, -1), 1, "each job must be a table of strings");
        int count = (int)lua_objlen(L, -1);
        for (int j = 1; j <= count; ++j) {
            lua_rawgeti(L, -1, j);
            luaL_argcheck(L, lua_type(L, -1) == LUA_TSTRING, 1, "each argument must be a string");
            lua_pop(L, 1);
        }
        if ((size_t)count > longest)
            longest = (size_t)count;
        lua_pop(L, 1);
    }

    /* From here on no Lua errors are raised: there are children running. */
    pid_t *pids = (pid_t *)calloc((size_t)(jobs > 0 ? jobs : 1), sizeof(pid_t));
    const char **argv = (const char **)calloc(longest + 2, sizeof(char *));
    if (!pids || !argv) {
        free(pids);
        free(argv);
        return luaL_error(L, "out of memory");
    }
    int next = 1, running = 0, failed = 0, failed_code = 0;
    while (next <= jobs || running > 0) {
        while (!failed && running < max && next <= jobs) {
            lua_rawgeti(L, 1, next);
            int count = (int)lua_objlen(L, -1);
            argv[0] = "luna";
            for (int j = 1; j <= count; ++j) {
                lua_rawgeti(L, -1, j);
                argv[j] = lua_tostring(L, -1); /* still alive: the job references it */
                lua_pop(L, 1);
            }
            argv[count + 1] = NULL;
            lua_pop(L, 1);
            pid_t pid;
            if (posix_spawn(&pid, "/proc/self/exe", NULL, NULL, (char *const *)argv, environ) != 0) {
                failed = next;
                failed_code = 127;
            } else {
                pids[next - 1] = pid;
                ++running;
            }
            ++next;
        }
        if (running == 0)
            break;
        int status;
        pid_t done = waitpid(-1, &status, 0);
        if (done < 0) {
            if (errno == EINTR)
                continue;
            break;
        }
        for (int i = 0; i < jobs; ++i) {
            if (pids[i] != done)
                continue;
            pids[i] = 0;
            --running;
            int code = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
            if (code != 0 && !failed) {
                failed = i + 1;
                failed_code = code;
            }
            break;
        }
    }
    free(pids);
    free(argv);

    if (failed) {
        lua_pushnil(L);
        lua_pushinteger(L, failed);
        lua_pushinteger(L, failed_code);
        return 3;
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* --- Process pool (luna test) -------------------------------------------------
 * pool() -> pool
 * pool:spawn({args...}, output, timeout) -> id
 *     Starts `luna <args...>` with stdout and stderr in the file `output`, in
 *     its own process group; after `timeout` seconds (0 = never) the whole
 *     group is killed.
 * pool:wait() -> id, code, timed_out, seconds | nil when nothing runs
 *     Waits for any job. */

#define POOL_TYPE "luna.internal.pool"

typedef struct {
    pid_t pid;
    int id;
    double started;
    double deadline; /* 0: no timeout */
    int killed;
} PoolJob;

typedef struct {
    PoolJob *jobs;
    int count;
    int capacity;
    int next_id;
} Pool;

static double monotonic(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
}

static Pool *check_pool(lua_State *L) {
    return (Pool *)luaL_checkudata(L, 1, POOL_TYPE);
}

/* Kills and reaps whatever is still running (errors, or the pool dropped). */
static int pool_gc(lua_State *L) {
    Pool *pool = check_pool(L);
    for (int i = 0; i < pool->count; ++i) {
        kill(-pool->jobs[i].pid, SIGKILL);
        waitpid(pool->jobs[i].pid, NULL, 0);
    }
    free(pool->jobs);
    pool->jobs = NULL;
    pool->count = pool->capacity = 0;
    return 0;
}

static int pool_spawn(lua_State *L) {
    Pool *pool = check_pool(L);
    luaL_checktype(L, 2, LUA_TTABLE);
    const char *output = luaL_checkstring(L, 3);
    double timeout = luaL_optnumber(L, 4, 0);
    int count = (int)lua_objlen(L, 2);
    const char **argv = (const char **)lua_newuserdata(L, sizeof(char *) * (size_t)(count + 2));
    argv[0] = "luna";
    for (int i = 1; i <= count; ++i) {
        lua_rawgeti(L, 2, i);
        luaL_argcheck(L, lua_type(L, -1) == LUA_TSTRING, 2, "arguments must be strings");
        argv[i] = lua_tostring(L, -1); /* alive: the table references it */
        lua_pop(L, 1);
    }
    argv[count + 1] = NULL;
    if (pool->count == pool->capacity) {
        int capacity = pool->capacity ? pool->capacity * 2 : 8;
        PoolJob *jobs = realloc(pool->jobs, sizeof(PoolJob) * (size_t)capacity);
        if (!jobs)
            return luaL_error(L, "out of memory");
        pool->jobs = jobs;
        pool->capacity = capacity;
    }

    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attr;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_addopen(&actions, 1, output, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    posix_spawn_file_actions_adddup2(&actions, 1, 2);
    posix_spawnattr_init(&attr);
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);
    posix_spawnattr_setpgroup(&attr, 0);
    pid_t pid;
    int rc = posix_spawn(&pid, "/proc/self/exe", &actions, &attr, (char *const *)argv, environ);
    posix_spawn_file_actions_destroy(&actions);
    posix_spawnattr_destroy(&attr);
    if (rc != 0)
        return luaL_error(L, "cannot start luna: %s", strerror(rc));

    double now = monotonic();
    PoolJob *job = &pool->jobs[pool->count++];
    job->pid = pid;
    job->id = ++pool->next_id;
    job->started = now;
    job->deadline = timeout > 0 ? now + timeout : 0;
    job->killed = 0;
    lua_pushinteger(L, job->id);
    return 1;
}

static int pool_wait(lua_State *L) {
    Pool *pool = check_pool(L);
    if (pool->count == 0)
        return 0;
    for (;;) {
        int status;
        pid_t done = waitpid(-1, &status, WNOHANG);
        if (done < 0 && errno != EINTR)
            return luaL_error(L, "waitpid: %s", strerror(errno));
        if (done > 0) {
            for (int i = 0; i < pool->count; ++i) {
                PoolJob job = pool->jobs[i];
                if (job.pid != done)
                    continue;
                pool->jobs[i] = pool->jobs[--pool->count];
                /* Anything the job left in its group goes too. */
                kill(-job.pid, SIGKILL);
                lua_pushinteger(L, job.id);
                lua_pushinteger(L, WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status));
                lua_pushboolean(L, job.killed);
                lua_pushnumber(L, monotonic() - job.started);
                return 4;
            }
            continue; /* not ours */
        }
        double now = monotonic();
        for (int i = 0; i < pool->count; ++i) {
            PoolJob *job = &pool->jobs[i];
            if (job->deadline > 0 && now >= job->deadline && !job->killed) {
                kill(-job->pid, SIGKILL);
                job->killed = 1;
            }
        }
        struct timespec pause = {0, 5 * 1000 * 1000};
        nanosleep(&pause, NULL);
    }
}

static int pool_new(lua_State *L) {
    Pool *pool = (Pool *)lua_newuserdata(L, sizeof(Pool));
    memset(pool, 0, sizeof(*pool));
    if (luaL_newmetatable(L, POOL_TYPE)) {
        static const luaL_Reg methods[] = {{"spawn", pool_spawn}, {"wait", pool_wait}, {NULL, NULL}};
        lua_newtable(L);
        luaL_register(L, NULL, methods);
        lua_setfield(L, -2, "__index");
        lua_pushcfunction(L, pool_gc);
        lua_setfield(L, -2, "__gc");
    }
    lua_setmetatable(L, -2);
    return 1;
}

static int prefix(lua_State *L) {
    lua_pushstring(L, luna_backend_prefix());
    return 1;
}

static int self_exe(lua_State *L) {
    char path[PATH_MAX];
    ssize_t size = readlink("/proc/self/exe", path, sizeof(path));
    if (size < 0 || (size_t)size >= sizeof(path))
        return fail_errno(L, "/proc/self/exe");
    lua_pushlstring(L, path, (size_t)size);
    return 1;
}

static int cpus(lua_State *L) {
    lua_pushinteger(L, online_cpus());
    return 1;
}

static int pid(lua_State *L) {
    lua_pushinteger(L, (lua_Integer)getpid());
    return 1;
}

/* Host triple, fixed when luna is compiled: the bytecode luna generates is
 * this machine's. */
#if defined(__x86_64__)
#define LUNA_HOST_ARCH "x86_64"
#elif defined(__aarch64__)
#define LUNA_HOST_ARCH "aarch64"
#elif defined(__riscv) && __riscv_xlen == 64
#define LUNA_HOST_ARCH "riscv64"
#else
#error "unsupported host architecture"
#endif

static int host_triple(lua_State *L) {
    lua_pushliteral(L, LUNA_HOST_ARCH "-unknown-linux-musl");
    return 1;
}

/* find_root(dir) -> the nearest directory from dir (absolute) upwards with a
 * Luna.toml | nil. The same function `luna run` uses. */
static int find_root(lua_State *L) {
    char *root = luna_runtime_find_root(luaL_checkstring(L, 1));
    if (!root) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushstring(L, root);
    free(root);
    return 1;
}

/* use_root(root, dir): module search in dir, chunknames relative to root
 * (luna_runtime_use_root), for the `luna test` children. */
static int use_root(lua_State *L) {
    luna_runtime_use_root(L, luaL_checkstring(L, 1), luaL_checkstring(L, 2));
    return 0;
}

/* loadfile(path, root) -> function | nil, error, with a chunkname relative
 * to root. */
static int load_file(lua_State *L) {
    if (luna_runtime_load_file(L, luaL_checkstring(L, 2), luaL_checkstring(L, 1)) != 0) {
        lua_pushnil(L);
        lua_insert(L, -2);
        return 2;
    }
    return 1;
}

/* now() -> seconds of a monotonic clock (durations only) */
static int now(lua_State *L) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    lua_pushnumber(L, (lua_Number)ts.tv_sec + (lua_Number)ts.tv_nsec / 1e9);
    return 1;
}

/* realpath(path) -> absolute path without symlinks | nil, error */
static int real_path(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    char *resolved = realpath(path, NULL);
    if (!resolved)
        return fail_errno(L, path);
    lua_pushstring(L, resolved);
    free(resolved);
    return 1;
}

/* embed_match(dir, {patterns...}) -> {paths...} | nil, error
 * The @std.embed matcher (src/std/embed/match.c), so that `luna build`
 * resolves declarations exactly like the module does under `luna run`. */
static int embed_match(lua_State *L) {
    const char *dir = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    int n = (int)lua_objlen(L, 2);
    const char **patterns = (const char **)lua_newuserdata(L, sizeof(char *) * (size_t)(n > 0 ? n : 1));
    for (int i = 1; i <= n; ++i) {
        lua_rawgeti(L, 2, i);
        luaL_argcheck(L, lua_type(L, -1) == LUA_TSTRING, 2, "patterns must be strings");
        patterns[i - 1] = lua_tostring(L, -1); /* alive: the table references it */
        lua_pop(L, 1);
    }
    struct luna_embed_list list;
    char err[512];
    if (luna_embed_match(dir, patterns, (size_t)n, &list, err, sizeof(err)) != 0) {
        lua_pushnil(L);
        lua_pushstring(L, err);
        return 2;
    }
    lua_createtable(L, (int)list.count, 0);
    for (size_t i = 0; i < list.count; ++i) {
        lua_pushstring(L, list.paths[i]);
        lua_rawseti(L, -2, (int)i + 1);
    }
    luna_embed_list_free(&list);
    return 1;
}

static const struct luna_embedded_lua *find_embedded(const char *name);

/* embedded(name) -> source, chunkname | nil
 * A Lua module embedded in luna (src/core/embedded.h): `luna build` compiles
 * the @std modules written in Lua from this copy. */
static int embedded(lua_State *L) {
    const struct luna_embedded_lua *m = find_embedded(luaL_checkstring(L, 1));
    if (!m) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushlstring(L, (const char *)m->data, m->size);
    lua_pushstring(L, m->chunkname);
    return 2;
}

static int luaopen_luna_internal(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"compile", compile},
        {"cpus", cpus},
        {"embed_match", embed_match},
        {"embedded", embedded},
        {"find_root", find_root},
        {"loadfile", load_file},
        {"use_root", use_root},
        {"host_triple", host_triple},
        {"list", list},
        {"mkdir_p", mkdir_p},
        {"now", now},
        {"pid", pid},
        {"pool", pool_new},
        {"prefix", prefix},
        {"realpath", real_path},
        {"run", run},
        {"self_exe", self_exe},
        {"sha256", sha256},
        {"stat", stat_path},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}

static const struct luna_embedded_lua *find_embedded(const char *name) {
    for (const struct luna_embedded_lua *m = luna_embedded_lua; m->name; ++m) {
        if (strcmp(m->name, name) == 0)
            return m;
    }
    return NULL;
}

int luna_compiler_load(lua_State *L, const char *name) {
    const struct luna_embedded_lua *m = find_embedded(name);
    if (!m) {
        lua_pushfstring(L, "no such embedded module: %s", name);
        return LUA_ERRFILE;
    }
    return luaL_loadbuffer(L, (const char *)m->data, m->size, m->chunkname);
}

/* package.preload loader for an embedded module (name in the upvalue). */
static int require_embedded(lua_State *L) {
    const char *name = lua_tostring(L, lua_upvalueindex(1));
    if (luna_compiler_load(L, name) != 0)
        return lua_error(L);
    lua_pushstring(L, name);
    lua_call(L, 1, 1);
    return 1;
}

void luna_compiler_preload(lua_State *L) {
    lua_getglobal(L, "package");
    lua_getfield(L, -1, "preload");
    lua_pushcfunction(L, luaopen_luna_internal);
    lua_setfield(L, -2, "luna.internal");
    for (const struct luna_embedded_lua *m = luna_embedded_lua; m->name; ++m) {
        if (strncmp(m->name, "luna.", 5) != 0)
            continue; /* luna_std_preload registers @std.* */
        lua_pushstring(L, m->name);
        lua_pushcclosure(L, require_embedded, 1);
        lua_setfield(L, -2, m->name);
    }
    lua_pop(L, 2);
}
