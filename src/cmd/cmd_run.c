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

#include "runtime/runtime.h"
#include "std/std.h"

#include "lauxlib.h"

#include <stdio.h>

static int load_script(lua_State *L, void *path) {
    return luaL_loadfile(L, (const char *)path);
}

int cmd_run(int argc, const char **argv) {
    if (argc < 1) {
        fputs("usage: luna run <script.lua> [arguments]\n", stderr);
        return 1;
    }
    /* arg[0] = script, arg[1..] = arguments, as in lua.c. */
    return luna_runtime_main("luna", argc, argv, luna_std_preload, load_script, (void *)argv[0]);
}
