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
#include <string.h>

/* @std and the internal `luna.*` modules (so the `luna build` pipeline can
 * be tested with Lua scripts). */
static void preload(lua_State *L) {
    luna_std_preload(L);
    luna_compiler_preload(L);
}

/* Modules are looked up next to the script and in its lib/, just like
 * `luna build` (src/build/resolve.lua): same program, same modules and same
 * file names in tracebacks, from any directory. No system paths and no C
 * modules (empty cpath), which a static binary would not have. */
static void set_search_path(lua_State *L, const char *script) {
    const char *slash = strrchr(script, '/');
    if (slash)
        lua_pushlstring(L, script, (size_t)(slash - script));
    else
        lua_pushliteral(L, ".");
    const char *dir = lua_tostring(L, -1);

    lua_getglobal(L, "package");
    lua_pushfstring(L, "%s/?.lua;%s/lib/?.lua", dir, dir);
    lua_setfield(L, -2, "path");
    lua_pushliteral(L, "");
    lua_setfield(L, -2, "cpath");
    lua_pop(L, 2);
}

static int load_script(lua_State *L, void *path) {
    set_search_path(L, (const char *)path);
    return luaL_loadfile(L, (const char *)path);
}

int cmd_run(int argc, const char **argv) {
    if (argc < 1) {
        fputs("usage: luna run <script.lua> [arguments]\n", stderr);
        return 1;
    }
    /* arg[0] = script, arg[1..] = arguments, as in lua.c. */
    return luna_runtime_main("luna", argc, argv, preload, load_script, (void *)argv[0]);
}
