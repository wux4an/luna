/*
 *  ___________________________
 * / luna/src/cmd/run/run.c    \
 * |                           |
 * | luna run command          |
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

#include "cmd/run/run.h"

#include "core/compiler.h"
#include "runtime/runtime.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lualib.h"

#include <stdlib.h>
#include <string.h>

/* @std and the internal `luna.*` modules (so the pipelines can be tested
 * with Lua scripts). */
static void preload(lua_State *L) {
    luna_std_preload(L);
    luna_compiler_preload(L);
}

/* Modules are looked up next to the script and in its lib/, just like
 * `luna build` (src/cmd/build/resolve.lua), and named relative to the
 * project root (or to the script's directory): same program, same modules
 * and same file names in tracebacks, from any directory. No system paths
 * and no C modules (empty cpath), which a static binary would not have. */
static int load_script(lua_State *L, void *script) {
    char *path = realpath((const char *)script, NULL);
    if (!path) /* luaL_loadfile gives the usual "cannot open" message */
        return luaL_loadfile(L, (const char *)script);
    char *slash = strrchr(path, '/');
    lua_pushlstring(L, path, slash == path ? 1 : (size_t)(slash - path));
    const char *dir = lua_tostring(L, -1);
    char *root = luna_runtime_find_root(dir);
    luna_runtime_use_root(L, root ? root : dir, dir);
    int status = luna_runtime_load_file(L, root ? root : dir, path);
    lua_remove(L, -2); /* dir */
    free(root);
    free(path);
    return status;
}

int luna_cmd_run_script(int argc, const char **argv) {
    /* arg[0] = script, arg[1..] = arguments, as in lua.c. */
    return luna_runtime_main("luna", argc, argv, preload, load_script, (void *)argv[0]);
}

/* run_script({script, arguments...}) -> exit status: the script in a Lua
 * state of its own (the command line's state stays out of its way). */
static int run_script(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    int argc = (int)lua_objlen(L, 1);
    if (argc < 1)
        return luaL_argerror(L, 1, "the script is missing");
    const char **argv = calloc((size_t)argc + 1, sizeof(char *));
    if (!argv)
        return luaL_error(L, "out of memory");
    for (int i = 0; i < argc; ++i) {
        lua_rawgeti(L, 1, i + 1);
        argv[i] = lua_tostring(L, -1); /* kept alive by the table */
        lua_pop(L, 1);
        if (!argv[i]) {
            free(argv);
            return luaL_argerror(L, 1, "strings expected");
        }
    }
    int status = luna_cmd_run_script(argc, argv);
    free(argv);
    lua_pushinteger(L, status);
    return 1;
}

void luna_cmd_run_register(lua_State *L) {
    lua_pushcfunction(L, run_script);
    lua_setfield(L, -2, "run_script");
}
