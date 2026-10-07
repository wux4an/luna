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

#include <string.h>

#define LUNA_VERSION "0.1.0"

/* luna.cmd.native: what the command line needs from C. */
static int open_native(lua_State *L) {
    lua_newtable(L);
    lua_pushliteral(L, LUNA_VERSION);
    lua_setfield(L, -2, "version");
    lua_pushinteger(L, (lua_Integer)luna_backend_api_version());
    lua_setfield(L, -2, "backend_api");
    luna_cmd_run_register(L);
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
     * line (docs/specs/luna-cli.md): luna starts as fast as a script can.
     * Its flags come before the file, so a first argument that is not a
     * flag is the file. */
    if (argc >= 3 && strcmp(argv[1], "run") == 0 && argv[2][0] != '-')
        return luna_cmd_run_script(argc - 2, argv + 2);

    return luna_runtime_main("luna", argc, argv, preload, load_app, NULL);
}
