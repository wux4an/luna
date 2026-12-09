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

#define _GNU_SOURCE /* sched_getaffinity, CPU_COUNT */

#include "core/compiler.h"

#include "core/embedded.h"
#include "core/sha256.h"
#include "std/embed/match.h"
#include "std/os.h"
#include "luna_backend.h"
#include "runtime/runtime.h"

#include "lauxlib.h"

/* Internal headers of Lua 5.1.5: used only here, to walk the compiled
 * function (Proto) and find the requires. lstate.h defines GCObject,
 * which the svalue macro needs (clangd marks it as unused). */
#include "lobject.h"
#include "lopcodes.h"
#include "lstate.h"

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#ifdef _WIN32
#include "std/winposix.h"
#include <process.h>
#else
#include <dirent.h>
#include <sched.h>
#include <sys/file.h>
#include <unistd.h>
#endif


static const char *string_constant(const Proto *p, int index) {
    if (index < 0 || index >= p->sizek)
        return NULL;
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

/* pcall(require, "<m>") compiles to
 *   GETGLOBAL A-1 "pcall" ; GETGLOBAL A "require" ; LOADK A+1 "<m>" ; CALL A-1 3
 * An optional require: not a module the program needs (it may be absent),
 * but one that a dependency may be kept for. Returns the name, or NULL. */
static const char *pcall_argument(const Proto *p, int pc) {
    if (pc < 1 || pc + 2 >= p->sizecode)
        return NULL;
    int a = GETARG_A(p->code[pc]);
    Instruction before = p->code[pc - 1];
    Instruction load = p->code[pc + 1];
    Instruction call = p->code[pc + 2];
    if (GET_OPCODE(before) != OP_GETGLOBAL || GETARG_A(before) != a - 1)
        return NULL;
    const char *fn = string_constant(p, GETARG_Bx(before));
    if (!fn || strcmp(fn, "pcall") != 0)
        return NULL;
    if (GET_OPCODE(load) != OP_LOADK || GETARG_A(load) != a + 1)
        return NULL;
    OpCode op = GET_OPCODE(call);
    if ((op != OP_CALL && op != OP_TAILCALL) || GETARG_A(call) != a - 1 || GETARG_B(call) != 3)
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
        /* SETLIST with C = 0 keeps its count in the next word: not an
         * instruction (a table of more than 25550 items has one). */
        if (GET_OPCODE(i) == OP_SETLIST && GETARG_C(i) == 0) {
            ++pc;
            continue;
        }
        if (GET_OPCODE(i) != OP_GETGLOBAL)
            continue;
        const char *global = string_constant(p, GETARG_Bx(i));
        if (!global || strcmp(global, "require") != 0)
            continue;
        int line = p->lineinfo ? p->lineinfo[pc] : 0;
        const char *name = literal_argument(p, pc);
        if (!name) {
            /* a dynamic use; pcall(require, "m") also names its module as `optional` */
            const char *optional = pcall_argument(p, pc);
            append(L, dynamic, NULL, line);
            if (optional) {
                lua_rawgeti(L, dynamic, (int)lua_objlen(L, dynamic));
                lua_pushstring(L, optional);
                lua_setfield(L, -2, "optional");
                lua_pop(L, 1);
            }
            continue;
        }
        append(L, requires, name, line);
    }
    for (int j = 0; j < p->sizep; ++j)
        scan(L, p->p[j], requires, dynamic);
}

/* --- @std.embed declarations (internals/specs/std-embed.md) ---------------------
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
        if (op == OP_SETLIST && GETARG_C(i) == 0) { /* its count is the next word */
            ++pc;
            continue;
        }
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
        if (op == OP_CLOSURE && GETARG_Bx(i) < (unsigned)p->sizep) {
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

/* The cores this process may run on: sched_getaffinity, so `taskset -c 1-3` counts 3 (and a
 * container's cpuset too); the online cores when the call fails. */
static int online_cpus(void) {
    return luna_os_cpus();
}

static int prefix(lua_State *L) {
    lua_pushstring(L, luna_backend_prefix());
    return 1;
}

static int self_exe(lua_State *L) {
    char path[PATH_MAX];
    if (luna_os_executable(path, sizeof(path)) != 0)
        return fail_errno(L, "the executable's path");
    lua_pushstring(L, path);
    return 1;
}

/* reach_reset(): luna.cmd calls it once the command line is built (see luna_runtime_reach_reset). */
static int reach_reset(lua_State *L) {
    luna_runtime_reach_reset(lua_tostring(L, 1));
    return 0;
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
#if defined(__APPLE__)
    lua_pushliteral(L, LUNA_HOST_ARCH "-apple-darwin");
#elif defined(_WIN32)
    lua_pushliteral(L, LUNA_HOST_ARCH "-unknown-windows-gnu");
#else
    lua_pushliteral(L, LUNA_HOST_ARCH "-unknown-linux-musl");
#endif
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
    luna_runtime_reach_module(m->name);
    lua_pushlstring(L, (const char *)m->data, m->size);
    lua_pushstring(L, m->chunkname);
    return 2;
}


#ifdef _WIN32
/* A lock held through LockFileEx (the system drops it when the process ends); the handle is the "fd". */
static int lock_try_lua(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *pid = luaL_checkstring(L, 2);
    HANDLE h = CreateFileA(path, GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_ALWAYS,
                           FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) {
        lua_pushnil(L);
        lua_pushstring(L, "cannot open the lock file");
        return 2;
    }
    OVERLAPPED overlapped;
    memset(&overlapped, 0, sizeof overlapped);
    /* (the byte locked is far past the text: a Windows lock is mandatory, so one on the first byte would keep the
     * owner's text from being read by the process that asks who holds it) */
    overlapped.Offset = 0x40000000;
    if (!LockFileEx(h, LOCKFILE_EXCLUSIVE_LOCK | LOCKFILE_FAIL_IMMEDIATELY, 0, 1, 0, &overlapped)) {
        char text[65] = "";
        DWORD n = 0;
        ReadFile(h, text, 64, &n, NULL);
        CloseHandle(h);
        lua_pushboolean(L, 0);
        lua_pushlstring(L, text, n);
        return 2;
    }
    DWORD n;
    SetFilePointer(h, 0, NULL, FILE_BEGIN);
    SetEndOfFile(h);
    WriteFile(h, pid, (DWORD)strlen(pid), &n, NULL);
    lua_pushinteger(L, (lua_Integer)(intptr_t)h);
    return 1;
}

static int lock_release_lua(lua_State *L) {
    CloseHandle((HANDLE)(intptr_t)luaL_checkinteger(L, 1));
    return 0;
}
#else
/* --- The guard's lock (internals/specs/dependencies.md, D36) ---------------------------------------
 * `<root>/.luna/lock` is held with flock(2): the kernel drops it when the process ends, however it ends,
 * so there is no stale lock to judge. The file is project-controlled, so it is never trusted: anything
 * that is not a regular file is removed first (a directory is moved aside), it is opened without
 * following a link and without blocking (a FIFO or a device never hangs it), and only 64 bytes of it
 * are read. The file itself is never unlinked by a holder (a waiter would hold an unlinked inode). */

/* internal.lock_try(path, pid) -> fd | nil, message | false, owner text
 * false: held by another (the second result is what the lock file says, for the message). */
static int lock_try_lua(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *pid = luaL_checkstring(L, 2);
    struct stat link_info;
    if (lstat(path, &link_info) == 0 && !S_ISREG(link_info.st_mode)) {
        if (S_ISDIR(link_info.st_mode)) {
            char moved[4096];
            snprintf(moved, sizeof moved, "%s.dir%d", path, (int)getpid());
            rename(path, moved);
        } else {
            unlink(path);
        }
    }
    int fd = open(path, O_RDWR | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0600);
    if (fd < 0) {
        lua_pushnil(L);
        lua_pushstring(L, strerror(errno));
        return 2;
    }
    struct stat info;
    if (fstat(fd, &info) != 0 || !S_ISREG(info.st_mode)) {
        close(fd);
        lua_pushnil(L);
        lua_pushstring(L, "not a regular file");
        return 2;
    }
    if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
        int busy = errno == EWOULDBLOCK;
        char text[65] = "";
        ssize_t n = busy ? pread(fd, text, 64, 0) : -1;
        int saved = errno;
        close(fd);
        if (!busy) {
            lua_pushnil(L);
            lua_pushstring(L, strerror(saved));
            return 2;
        }
        lua_pushboolean(L, 0);
        lua_pushlstring(L, text, n > 0 ? (size_t)n : 0);
        return 2;
    }
    /* the file we hold must still be the one at the path (it may have been moved aside meanwhile) */
    struct stat again;
    if (lstat(path, &again) != 0 || again.st_ino != info.st_ino || again.st_dev != info.st_dev) {
        close(fd);
        lua_pushboolean(L, 0);
        lua_pushliteral(L, "");
        return 2;
    }
    if (ftruncate(fd, 0) == 0) {
        ssize_t ignored = pwrite(fd, pid, strlen(pid), 0);
        (void)ignored;
    }
    lua_pushinteger(L, fd);
    return 1;
}

/* internal.lock_release(fd) */
static int lock_release_lua(lua_State *L) {
    close((int)luaL_checkinteger(L, 1));
    return 0;
}

#endif

/* --- The mirror of the locked dependencies (internals/specs/dependencies.md, D34) ----------------------
 *
 * `.luna/deps/stamp` vouches that the mirror is what luna wrote for this Luna.lock:
 *
 *   luna deps 3
 *   lock <sha256 of Luna.lock's bytes>
 *   d|f <size> <mtime> <ctime> <path>   every directory and file of each package, and `path`
 *   mac <hex>                     HMAC-SHA256 over everything above, keyed with <cache>/deps.key
 *
 * The key is made by luna on the machine and never leaves it, so a `.luna/deps` that arrives with
 * a repository (any stamp it carries) fails the MAC and is made again from the cache. A file or
 * directory changed (or added or removed) after luna wrote it changes its size or times (the
 * ctime cannot be set by a program), so verifying costs one lstat per entry and no hashing. */

/* a time as nanoseconds: a change in the same second is seen too */
#ifndef EKEYREJECTED
/* Linux's "key was rejected by service"; here a private signal between two functions (macOS has no such errno). */
#define EKEYREJECTED 200
#endif

#ifndef O_BINARY
#define O_BINARY 0
#endif
#ifdef _WIN32
#define mirror_getpid() _getpid()
#else
#define mirror_getpid() getpid()
#endif

/* What the stamp records about an entry, from the system's own calls (the rest of the mirror is the same on every
 * system). `kind`: 1 a directory, 2 a regular file, 3 anything else (a link, a reparse point, a device). The times are
 * the modification and the change times: nanoseconds on POSIX (the ctime cannot be set by a program), 100 ns ticks
 * of the last write and of the creation on Windows. */
struct mstat {
    int kind;
    long long size, mtime, ctime;
};

#ifdef _WIN32
static int mirror_lstat(const char *path, struct mstat *out) {
    WIN32_FILE_ATTRIBUTE_DATA data;
    if (!GetFileAttributesExA(path, GetFileExInfoStandard, &data))
        return -1;
    out->kind = (data.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)
        ? 3
        : (data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) ? 1 : 2;
    out->size = ((long long)data.nFileSizeHigh << 32) | data.nFileSizeLow;
    out->mtime = ((long long)data.ftLastWriteTime.dwHighDateTime << 32) | data.ftLastWriteTime.dwLowDateTime;
    out->ctime = ((long long)data.ftCreationTime.dwHighDateTime << 32) | data.ftCreationTime.dwLowDateTime;
    return 0;
}

static int mirror_compare(const void *a, const void *b) {
    return strcmp(*(char *const *)a, *(char *const *)b);
}

/* The names in a directory (without . and ..), sorted: a malloc'd array, its count, or -1. */
static int mirror_list(const char *dir, char ***names) {
    size_t n = strlen(dir) + 3;
    char *pattern = malloc(n);
    if (!pattern)
        return -1;
    snprintf(pattern, n, "%s/*", dir);
    WIN32_FIND_DATAA found;
    HANDLE h = FindFirstFileA(pattern, &found);
    free(pattern);
    if (h == INVALID_HANDLE_VALUE)
        return -1;
    char **list = NULL;
    int count = 0, cap = 0;
    do {
        if (strcmp(found.cFileName, ".") == 0 || strcmp(found.cFileName, "..") == 0)
            continue;
        if (count == cap) {
            cap = cap ? cap * 2 : 16;
            char **grown = realloc(list, (size_t)cap * sizeof *list);
            if (!grown)
                goto fail;
            list = grown;
        }
        list[count] = strdup(found.cFileName);
        if (!list[count])
            goto fail;
        ++count;
    } while (FindNextFileA(h, &found));
    FindClose(h);
    qsort(list, (size_t)count, sizeof *list, mirror_compare);
    *names = list;
    return count;
fail:
    FindClose(h);
    for (int i = 0; i < count; ++i)
        free(list[i]);
    free(list);
    return -1;
}
#else
#if defined(__APPLE__)
#define STAT_MTIM(st) ((st).st_mtimespec)
#define STAT_CTIM(st) ((st).st_ctimespec)
#else
#define STAT_MTIM(st) ((st).st_mtim)
#define STAT_CTIM(st) ((st).st_ctim)
#endif
#define NANOS(t) ((long long)(t).tv_sec * 1000000000LL + (long long)(t).tv_nsec)

static int mirror_lstat(const char *path, struct mstat *out) {
    struct stat st;
    if (lstat(path, &st) != 0)
        return -1;
    out->kind = S_ISDIR(st.st_mode) ? 1 : S_ISREG(st.st_mode) ? 2 : 3;
    out->size = (long long)st.st_size;
    out->mtime = NANOS(STAT_MTIM(st));
    out->ctime = NANOS(STAT_CTIM(st));
    return 0;
}

static int mirror_list(const char *dir, char ***names) {
    struct dirent **list;
    int count = scandir(dir, &list, NULL, alphasort);
    if (count < 0)
        return -1;
    char **out = malloc(sizeof *out * (size_t)(count ? count : 1));
    int n = 0;
    for (int i = 0; i < count; ++i) {
        if (out && strcmp(list[i]->d_name, ".") != 0 && strcmp(list[i]->d_name, "..") != 0)
            out[n++] = strdup(list[i]->d_name);
        free(list[i]);
    }
    free(list);
    if (!out)
        return -1;
    *names = out;
    return n;
}
#endif

static void mirror_free_list(char **names, int count) {
    for (int i = 0; i < count; ++i)
        free(names[i]);
    free(names);
}
#define MIRROR_MAGIC "luna deps 3\n"
#define MIRROR_MAX_FILE (16u * 1024 * 1024)

struct mbuf {
    char *data;
    size_t size, cap;
};

static int mbuf_add(struct mbuf *b, const char *text, size_t n) {
    if (b->size + n + 1 > b->cap) {
        size_t cap = b->cap ? b->cap * 2 : 4096;
        while (cap < b->size + n + 1)
            cap *= 2;
        char *data = realloc(b->data, cap);
        if (!data)
            return -1;
        b->data = data;
        b->cap = cap;
    }
    memcpy(b->data + b->size, text, n);
    b->size += n;
    b->data[b->size] = '\0';
    return 0;
}

static char *read_whole(const char *path, size_t *size) {
    FILE *f = fopen(path, "rb");
    if (!f)
        return NULL;
    char *data = malloc(MIRROR_MAX_FILE + 1);
    if (!data) {
        fclose(f);
        return NULL;
    }
    size_t n = fread(data, 1, MIRROR_MAX_FILE + 1, f);
    int bad = ferror(f) || n > MIRROR_MAX_FILE;
    fclose(f);
    if (bad) {
        free(data);
        return NULL;
    }
    data[n] = '\0';
    *size = n;
    return data;
}

static void to_hex(const unsigned char *digest, size_t n, char *out) {
    for (size_t i = 0; i < n; ++i) {
        out[2 * i] = "0123456789abcdef"[digest[i] >> 4];
        out[2 * i + 1] = "0123456789abcdef"[digest[i] & 15];
    }
    out[2 * n] = '\0';
}

static void hmac_sha256(const char *key, size_t key_size, const char *message, size_t size,
                        unsigned char out[32]) {
    unsigned char block[64] = {0}, inner[32];
    if (key_size > 64) {
        luna_sha256(key, key_size, block);
    } else {
        memcpy(block, key, key_size);
    }
    unsigned char *buffer = malloc(64 + (size > 32 ? size : 32));
    if (!buffer) {
        memset(out, 0, 32);
        return;
    }
    for (int i = 0; i < 64; ++i)
        buffer[i] = block[i] ^ 0x36;
    memcpy(buffer + 64, message, size);
    luna_sha256(buffer, 64 + size, inner);
    for (int i = 0; i < 64; ++i)
        buffer[i] = block[i] ^ 0x5c;
    memcpy(buffer + 64, inner, 32);
    luna_sha256(buffer, 96, out);
    free(buffer);
}

/* The cache directory, as luna.cmd.build.runtime.cache_dir has it. */
static char *cache_directory(void) {
    const char *luna = getenv("LUNA_CACHE_DIR");
    const char *xdg = getenv("XDG_CACHE_HOME");
    const char *home = getenv("HOME");
    const char *tail = "";
    const char *base;
    if (luna && *luna) {
        base = luna;
    } else if (xdg && *xdg) {
        base = xdg;
        tail = "/luna";
    } else if (home && *home && !(getenv("LOCALAPPDATA") && *getenv("LOCALAPPDATA"))) {
        base = home;
        tail = "/.cache/luna";
    } else if (getenv("LOCALAPPDATA") && *getenv("LOCALAPPDATA")) {
        base = getenv("LOCALAPPDATA");
        tail = "/luna/cache";
    } else if (home && *home) {
        base = home;
        tail = "/.cache/luna";
    } else {
        return NULL;
    }
    size_t n = strlen(base) + strlen(tail) + 1;
    char *path = malloc(n);
    if (path)
        snprintf(path, n, "%s%s", base, tail);
    return path;
}

static void make_parents(char *path) {
    for (char *p = path + 1; *p; ++p) {
        if (*p == '/') {
            *p = '\0';
            mkdir(path, 0700);
            *p = '/';
        }
    }
    mkdir(path, 0700);
}

/* Set when the cache's key (or its directory) is not private to this user: nothing is trusted then
 * (internals/specs/dependencies.md, D39). */
static int key_refused;

/* The cache directory is the trust root of the mirrors: a directory this user owns that others
 * cannot write to. 1 when it is (or does not exist yet), 0 when it is somebody else's. */
static int private_directory(const char *path) {
#ifdef _WIN32
    /* the user's profile is private by its ACLs; a link or a plain file there is refused */
    struct mstat st;
    if (mirror_lstat(path, &st) != 0)
        return GetLastError() == ERROR_FILE_NOT_FOUND || GetLastError() == ERROR_PATH_NOT_FOUND;
    return st.kind == 1;
#else
    struct stat st;
    if (stat(path, &st) != 0)
        return errno == ENOENT;
    return S_ISDIR(st.st_mode) && st.st_uid == geteuid() && (st.st_mode & 002) == 0;
#endif
}

/* Reads the 64 hex digits of the key file, which must be a regular file of this user that no one else
 * can read or write, opened without following a link. 1 when it was read, 0 when it is missing or
 * unusable (`key_refused` says which). */
static int read_key_file(const char *path, char key[65]) {
#ifdef _WIN32
    struct mstat info;
    if (mirror_lstat(path, &info) == 0 && info.kind != 2) {
        key_refused = 1;
        return 0;
    }
#endif
    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC | O_BINARY);
    if (fd < 0) {
        if (errno != ENOENT)
            key_refused = 1;
        return 0;
    }
    struct stat st;
    char text[80];
    ssize_t n = -1;
#ifdef _WIN32
    if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode))
#else
    if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_uid == geteuid() && (st.st_mode & 077) == 0)
#endif
        n = read(fd, text, sizeof text);
    else
        key_refused = 1;
    close(fd);
    if (n < 64)
        return 0;
    for (int i = 0; i < 64; ++i)
        if (!((text[i] >= '0' && text[i] <= '9') || (text[i] >= 'a' && text[i] <= 'f')))
            return 0;
    memcpy(key, text, 64);
    key[64] = '\0';
    return 1;
}

/* The machine's key for stamps: 64 hex digits in `<cache>/deps.key`, made when `create`. Returns its
 * length (64) in `key`, or 0. A key that is not private to this user (a link, another owner, group or
 * other bits), or in a cache directory somebody else owns or can write, is refused: `key_refused`. */
static int mirror_key(char key[65], int create) {
    key_refused = 0;
    char *cache = cache_directory();
    if (!cache)
        return 0;
    if (!private_directory(cache)) {
        key_refused = 1;
        free(cache);
        return 0;
    }
    size_t n = strlen(cache) + sizeof("/deps.key") + 32;
    char *path = malloc(n);
    if (!path) {
        free(cache);
        return 0;
    }
    snprintf(path, n, "%s/deps.key", cache);
    int result = 0;
    for (int attempt = 0; attempt < 2 && !result; ++attempt) {
        if (read_key_file(path, key)) {
            result = 64;
            break;
        }
        if (key_refused || !create || attempt)
            break;
        unsigned char random[32];
        if (luna_os_random(random, sizeof random) != 0)
            break;
        char hex[65];
        to_hex(random, 32, hex);
        make_parents(cache);
        char *temporary = malloc(n + 16);
        if (!temporary)
            break;
        snprintf(temporary, n + 16, "%s.%d", path, (int)mirror_getpid());
        int fd = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_BINARY, 0600);
        if (fd >= 0) {
            ssize_t written = write(fd, hex, 64);
            close(fd);
            if (written == 64)
                link(temporary, path); /* another luna may have won: its key is read next */
            unlink(temporary);
        }
        free(temporary);
    }
    free(path);
    free(cache);
    return result;
}

static char *join_path(const char *a, const char *b) {
    size_t n = strlen(a) + strlen(b) + 2;
    char *path = malloc(n);
    if (path)
        snprintf(path, n, "%s/%s", a, b);
    return path;
}

static char *lock_hash(const char *root, char hex[65]) {
    char *file = join_path(root, "Luna.lock");
    if (!file)
        return NULL;
    size_t size;
    char *text = read_whole(file, &size);
    free(file);
    if (!text)
        return NULL;
    unsigned char digest[32];
    luna_sha256(text, size, digest);
    free(text);
    to_hex(digest, 32, hex);
    return hex;
}

/* Appends the entries of a package directory (`relative` under `base`), sorted. */
static int mirror_entries(const char *base, const char *relative, struct mbuf *out) {
    /* a name with a newline cannot be one line of the stamp (and no module has one) */
    if (strchr(relative, '\n'))
        return -1;
    char *full = join_path(base, relative);
    if (!full)
        return -1;
    struct mstat st;
    if (mirror_lstat(full, &st) != 0 || st.kind != 1) {
        free(full);
        return -1;
    }
    char line[96];
    snprintf(line, sizeof line, "d 0 %lld %lld ", st.mtime, st.ctime);
    if (mbuf_add(out, line, strlen(line)) || mbuf_add(out, relative, strlen(relative)) || mbuf_add(out, "\n", 1)) {
        free(full);
        return -1;
    }
    char **list;
    int count = mirror_list(full, &list);
    free(full);
    if (count < 0)
        return -1;
    int result = 0;
    for (int i = 0; i < count && result == 0; ++i) {
        const char *name = list[i];
        if (strchr(name, '\n')) {
            result = -1;
            break;
        }
        char *child = join_path(relative, name);
        char *child_full = child ? join_path(base, child) : NULL;
        if (!child_full || mirror_lstat(child_full, &st) != 0) {
            result = -1;
        } else if (st.kind == 1) {
            result = mirror_entries(base, child, out);
        } else if (st.kind == 2) {
            snprintf(line, sizeof line, "f %lld %lld %lld ", st.size, st.mtime, st.ctime);
            result = mbuf_add(out, line, strlen(line)) || mbuf_add(out, child, strlen(child)) || mbuf_add(out, "\n", 1);
        } else {
            result = -1; /* a link or a special file: not something luna wrote */
        }
        free(child);
        free(child_full);
    }
    mirror_free_list(list, count);
    return result;
}

/* Writes `<root>/.luna/deps/stamp` for the mirror as it is now. 0 on success, else an errno. */
int luna_mirror_seal(const char *root) {
    char hash[65], key[65];
    if (!lock_hash(root, hash))
        return ENOENT;
    if (!mirror_key(key, 1))
        return key_refused ? EKEYREJECTED : EACCES;
    char *base = join_path(root, ".luna/deps");
    if (!base)
        return ENOMEM;
    struct mbuf out = {0};
    char head[160];
    snprintf(head, sizeof head, MIRROR_MAGIC "lock %s\n", hash);
    int failed = mbuf_add(&out, head, strlen(head));
    char **list = NULL;
    int count = failed ? -1 : mirror_list(base, &list);
    if (count < 0)
        failed = 1;
    struct mstat st;
    for (int i = 0; i < count && !failed; ++i) {
        const char *name = list[i];
        if (name[0] == '.')
            continue; /* ., .., and the .new<pid> a crashed sync left */
        if (strcmp(name, "stamp") == 0)
            continue;
        char *full = join_path(base, name);
        if (!full || mirror_lstat(full, &st) != 0) {
            failed = 1;
        } else if (st.kind == 1) {
            failed = mirror_entries(base, name, &out);
        } else if (strcmp(name, "path") == 0 && st.kind == 2) {
            char line[96];
            snprintf(line, sizeof line, "f %lld %lld %lld path\n", st.size, st.mtime, st.ctime);
            failed = mbuf_add(&out, line, strlen(line));
        } else {
            failed = 1;
        }
        free(full);
    }
    if (count >= 0)
        mirror_free_list(list, count);
    int code = 0;
    if (!failed) {
        unsigned char mac[32];
        hmac_sha256(key, 64, out.data, out.size, mac);
        char hex[65];
        to_hex(mac, 32, hex);
        if (mbuf_add(&out, "mac ", 4) || mbuf_add(&out, hex, 64) || mbuf_add(&out, "\n", 1)) {
            code = ENOMEM;
        } else {
            char *temporary = join_path(base, ".stamp.tmp");
            char *final = join_path(base, "stamp");
            int fd = temporary ? open(temporary, O_WRONLY | O_CREAT | O_TRUNC | O_BINARY, 0644) : -1;
            if (fd < 0 || !final) {
                code = errno ? errno : ENOMEM;
            } else {
                if (write(fd, out.data, out.size) != (ssize_t)out.size)
                    code = EIO;
                if (close(fd) != 0 && !code)
                    code = EIO;
                if (!code && rename(temporary, final) != 0)
                    code = errno;
            }
            if (code && temporary)
                unlink(temporary);
            free(temporary);
            free(final);
        }
    } else {
        code = EINVAL;
    }
    free(out.data);
    free(base);
    return code;
}

/* Does `<root>/.luna/deps` match Luna.lock, as luna wrote it? */
int luna_mirror_valid(const char *root) {
    char hash[65], key[65];
    if (!lock_hash(root, hash) || !mirror_key(key, 0))
        return 0;
    char *base = join_path(root, ".luna/deps");
    char *file = base ? join_path(base, "stamp") : NULL;
    size_t size = 0;
    char *text = file ? read_whole(file, &size) : NULL;
    free(file);
    int valid = 0;
    if (!text) {
        free(base);
        return 0;
    }
    /* the MAC line is the last one */
    char *mac_line = NULL;
    for (char *p = text; (p = strstr(p, "\nmac ")); ++p)
        mac_line = p + 1;
    if (!mac_line || size < 4 || size - (size_t)(mac_line - text) != 4 + 64 + 1 || text[size - 1] != '\n')
        goto done;
    unsigned char mac[32];
    char hex[65];
    hmac_sha256(key, 64, text, (size_t)(mac_line - text), mac);
    to_hex(mac, 32, hex);
    unsigned char difference = 0;
    for (int i = 0; i < 64; ++i)
        difference |= (unsigned char)(hex[i] ^ mac_line[4 + i]);
    if (difference)
        goto done;
    /* the header: this lock */
    char expected[160];
    snprintf(expected, sizeof expected, MIRROR_MAGIC "lock %s\n", hash);
    size_t head = strlen(expected);
    if (strncmp(text, expected, head) != 0)
        goto done;
    /* every entry is what luna wrote */
    char *line = text + head;
    while (line < mac_line) {
        char *end = strchr(line, '\n');
        char kind;
        long long entry_size, mtime, ctime_value;
        int consumed = 0;
        if (!end || sscanf(line, "%c %lld %lld %lld %n", &kind, &entry_size, &mtime, &ctime_value, &consumed) != 4
            || consumed == 0)
            goto done;
        if (consumed > end - line)
            goto done;
        *end = '\0';
        const char *relative = line + consumed;
        if (!*relative || relative[0] == '/' || luna_path_has_parent(relative))
            goto done;
        char *full = join_path(base, relative);
        struct mstat st;
        int ok = full && mirror_lstat(full, &st) == 0 && st.mtime == mtime && st.ctime == ctime_value
            && ((kind == 'd' && st.kind == 1) || (kind == 'f' && st.kind == 2 && st.size == entry_size));
        free(full);
        if (!ok)
            goto done;
        line = end + 1;
    }
    valid = 1;
done:
    free(text);
    free(base);
    return valid;
}

/* internal.mirror_valid(root) -> valid */
static int mirror_valid_lua(lua_State *L) {
    lua_pushboolean(L, luna_mirror_valid(luaL_checkstring(L, 1)));
    return 1;
}

/* internal.mirror_seal(root) -> true | nil, message */
static int mirror_seal_lua(lua_State *L) {
    int code = luna_mirror_seal(luaL_checkstring(L, 1));
    if (code == 0) {
        lua_pushboolean(L, 1);
        return 1;
    }
    lua_pushnil(L);
    lua_pushstring(L, strerror(code));
    lua_pushstring(L, code == EKEYREJECTED ? "key" : "error");
    return 3;
}

/* internal.mirror_key_refused() -> boolean: the last check found the cache's key or directory not
 * private to this user. */
static int mirror_key_refused_lua(lua_State *L) {
    char key[65];
    mirror_key(key, 0);
    lua_pushboolean(L, key_refused);
    return 1;
}


static int luaopen_luna_internal(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"compile", compile},
        {"cpus", cpus},
        {"reach_reset", reach_reset},
        {"embed_match", embed_match},
        {"embedded", embedded},
        {"find_root", find_root},
        {"loadfile", load_file},
        {"lock_release", lock_release_lua},
        {"lock_try", lock_try_lua},
        {"mirror_key_refused", mirror_key_refused_lua},
        {"mirror_seal", mirror_seal_lua},
        {"mirror_valid", mirror_valid_lua},
        {"use_root", use_root},
        {"host_triple", host_triple},
        {"pid", pid},
        {"prefix", prefix},
        {"self_exe", self_exe},
        {"sha256", sha256},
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
    luna_runtime_reach_module(name);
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
