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
#include "cmd/run/run.h"
#include "core/compiler.h"
#include "runtime/runtime.h"
#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define LUNA_VERSION "0.1.0"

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
    lua_pushliteral(L, LUNA_VERSION);
    lua_setfield(L, -2, "version");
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
    if (argc >= 3 && strcmp(argv[1], "run") == 0 && argv[2][0] != '-')
        return luna_cmd_run_script(argc - 2, argv + 2);

    return luna_runtime_main("luna", argc, argv, preload, load_app, NULL);
}
