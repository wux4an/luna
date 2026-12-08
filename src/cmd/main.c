/*
 *  ___________________________
 * / luna/src/cmd/main.c           \
 * |                           |
 * | Luna entrypoint           |
 * |                           |
 * | License: MPL 2.0          |
 * |                           |
 * \ Copyright (c) 2026 wux4an /
 *  ---------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "luna_backend.h"
#include "luna_build.h"
#include "cmd/run/run.h"
#include "core/compiler.h"
#include "runtime/runtime.h"
#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#ifdef _WIN32
#include "std/winposix.h" /* realpath */
#endif

/* read(fd, n): one read(2) of at most n bytes (luna lsp reads stdin
 * after async.readable, which stdio's buffer would fool): the bytes, ""
 * at the end, or nil and a message. */
static int native_read(lua_State *L) {
    int fd = luaL_checkint(L, 1);
    lua_Integer n = luaL_checkinteger(L, 2);
    luaL_argcheck(L, n > 0 && n <= (1 << 24), 2, "from 1 to 16 MiB");
    char *buffer = malloc((size_t)n);
    if (!buffer)
        return luaL_error(L, "out of memory");
    ssize_t got;
    do {
        got = read(fd, buffer, (size_t)n);
    } while (got < 0 && errno == EINTR);
    if (got < 0) {
        int err = errno;
        free(buffer);
        lua_pushnil(L);
        lua_pushstring(L, strerror(err));
        return 2;
    }
    lua_pushlstring(L, buffer, (size_t)got);
    free(buffer);
    return 1;
}

/* luna.cmd.native: what the command line needs from C. */
static int open_native(lua_State *L) {
    lua_newtable(L);
    /* what the build knows (build/gen/luna_build.h, internals/specs/build-info.md) */
    lua_pushliteral(L, LUNA_VERSION);
    lua_setfield(L, -2, "version");
    lua_newtable(L);
    lua_pushliteral(L, LUNA_VERSION);
    lua_setfield(L, -2, "version");
    lua_pushliteral(L, LUNA_VERSION_BASE);
    lua_setfield(L, -2, "base");
    lua_pushliteral(L, LUNA_RELEASE_NAME);
    lua_setfield(L, -2, "name");
    lua_pushliteral(L, LUNA_CHANNEL);
    lua_setfield(L, -2, "channel");
    lua_pushliteral(L, LUNA_COMMIT);
    lua_setfield(L, -2, "commit");
    lua_pushliteral(L, LUNA_LUA_VERSION);
    lua_setfield(L, -2, "lua");
    lua_pushliteral(L, LUNA_LLVM_VERSION);
    lua_setfield(L, -2, "llvm");
    lua_pushliteral(L, LUNA_TARGET);
    lua_setfield(L, -2, "target");
    lua_setfield(L, -2, "build");
    lua_pushinteger(L, (lua_Integer)luna_backend_api_version());
    lua_setfield(L, -2, "backend_api");
    luna_cmd_run_register(L);
    lua_pushcfunction(L, native_read);
    lua_setfield(L, -2, "read");
    return 1;
}

static void preload(lua_State *L) {
    luna_std_preload(L);
    luna_compiler_preload(L);
    lua_getglobal(L, "package");
    lua_getfield(L, -1, "preload");
    lua_pushcfunction(L, open_native);
    lua_setfield(L, -2, "luna.cmd.native");
    lua_pop(L, 2);
}

/* The command line: an @std.cli app (src/cmd/cmd.lua) on the arguments
 * after "luna"; its exit code is the process's. */
static int load_app(lua_State *L, void *unused) {
    (void)unused;
    static const char chunk[] = "local app = require('luna.cmd')\n"
                                "os.exit(app:run({...}))\n";
    return luaL_loadbuffer(L, chunk, sizeof chunk - 1, "=luna");
}

/* Can the script run on the fast path? A project with a Luna.lock may have dependencies to fetch
 * or C modules to build, which only the command line does (internals/specs/dependencies.md, D17):
 * the fast path is for a project without a lock, and for one whose mirror `.luna/deps` is the one
 * luna wrote for this lock (a stamp keyed with the machine's key, D34) and whose lock has no C
 * modules. Anything else takes the command line, which makes the mirror. */
static int project_fast_dir(const char *dir) {
    char *root = luna_runtime_find_root(dir);
    if (!root)
        return 1;
    size_t n = strlen(root);
    char *lock = malloc(n + sizeof("/Luna.lock"));
    int fast = 1;
    if (lock) {
        strcpy(lock, root);
        strcpy(lock + n, (n == 1 && root[0] == '/') ? "Luna.lock" : "/Luna.lock");
        if (access(lock, F_OK) == 0) {
            fast = luna_mirror_valid(root);
        }
        free(lock);
    }
    free(root);
    return fast;
}

static int project_fast(const char *script) {
    char *path = realpath(script, NULL);
    if (!path)
        return 1;
    char *slash = strrchr(path, '/');
    if (slash == path)
        slash[1] = '\0';
    else if (slash)
        *slash = '\0';
    int fast = project_fast_dir(path);
    free(path);
    return fast;
}

/* The same for code without a file (`luna -e`, `luna -`): the project is the current directory's. */
static int inline_fast(void) {
    char *cwd = getcwd(NULL, 0);
    if (!cwd)
        return 1;
    int fast = project_fast_dir(cwd);
    free(cwd);
    return fast;
}

/* Reads all of standard input; NULL on an error. */
static char *read_stdin(size_t *size) {
    size_t capacity = 64 * 1024, used = 0;
    char *buffer = malloc(capacity);
    if (!buffer)
        return NULL;
    for (;;) {
        if (used == capacity) {
            capacity *= 2;
            char *grown = realloc(buffer, capacity);
            if (!grown) {
                free(buffer);
                return NULL;
            }
            buffer = grown;
        }
        ssize_t got = read(0, buffer + used, capacity - used);
        if (got < 0 && errno == EINTR)
            continue;
        if (got < 0) {
            free(buffer);
            return NULL;
        }
        if (got == 0)
            break;
        used += (size_t)got;
    }
    *size = used;
    return buffer;
}

int main(int argc, const char **argv) {
    /* The compiler and the tools go first: their flags are LLVM's, not
     * luna's, and the internal jobs also invoke them (-cc1, ld.lld). */
    int handled;
    int result = luna_backend_main(argc, argv, &handled);
    if (handled)
        return result;

    /* `luna run <file> [args]` runs the script without loading the command
     * line (internals/specs/luna-cli.md): luna starts as fast as a script can.
     * Its flags come before the file, so a first argument that is not a
     * flag is the file. */
    if (argc >= 3 && strcmp(argv[1], "run") == 0 && argv[2][0] != '-' && project_fast(argv[2]))
        return luna_cmd_run_script(argc - 2, argv + 2);

    /* `luna -e <code> [args]`, `luna - [args]` and `luna run - [args]` (internals/specs/luna-repl.md): code without a file,
     * on the same fast path, as `luna run <file>`: arg[0] is the flag and the program's arguments follow
     * it. Without code, with a terminal as stdin, or in a project whose dependencies need the command
     * line (see project_fast), the command line deals with it. */
    if (argc >= 3 && strcmp(argv[1], "-e") == 0 && inline_fast()) {
        const char **av = malloc(((size_t)argc) * sizeof *av);
        if (av) {
            av[0] = "-e";
            for (int i = 3; i < argc; ++i)
                av[i - 2] = argv[i];
            int status = luna_cmd_run_inline("=(command line)", argv[2], strlen(argv[2]), 0, argc - 2, av);
            free(av);
            return status;
        }
    }
    /* `luna run - [args]` is `luna -`: the same program on standard input (the arguments after the
     * `-` are the program's, whatever they look like). */
    int stdin_at = 0;
    if (argc >= 2 && strcmp(argv[1], "-") == 0)
        stdin_at = 1;
    else if (argc >= 3 && strcmp(argv[1], "run") == 0 && strcmp(argv[2], "-") == 0)
        stdin_at = 2;
    if (stdin_at && !isatty(0) && inline_fast()) {
        size_t size = 0;
        char *code = read_stdin(&size);
        if (code) {
            int status = luna_cmd_run_inline("=stdin", code, size, 1, argc - stdin_at, argv + stdin_at);
            free(code);
            return status;
        }
    }

    return luna_runtime_main("luna", argc, argv, preload, load_app, NULL);
}
