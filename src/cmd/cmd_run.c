/*
 *  ___________________________
 * / luna/src/cmd/cmd_run.c    \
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

#include "cmd/cmd_run.h"

#include "core/compiler.h"
#include "runtime/runtime.h"
#include "std/std.h"

#include "lauxlib.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* @std and the internal `luna.*` modules (so the `luna build` pipeline can
 * be tested with Lua scripts). */
static void preload(lua_State *L) {
    luna_std_preload(L);
    luna_compiler_preload(L);
}

/* Modules are looked up next to the script and in its lib/, just like
 * `luna build` (src/build/resolve.lua), and named relative to the project
 * root (or to the script's directory): same program, same modules and same
 * file names in tracebacks, from any directory. No system paths and no C
 * modules (empty cpath), which a static binary would not have. */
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

int cmd_run(int argc, const char **argv) {
    if (argc < 1) {
        fputs("usage: luna run <script.lua> [arguments]\n", stderr);
        return 1;
    }
    /* arg[0] = script, arg[1..] = arguments, as in lua.c. */
    return luna_runtime_main("luna", argc, argv, preload, load_script, (void *)argv[0]);
}
