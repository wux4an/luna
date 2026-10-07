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
 * `luna build` (src/cmd/build/resolve.lua), and named relative to the project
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

/* The project's entry (the nearest Luna.toml upwards), read with the same
 * code as `luna build` (luna.cmd.lib.config) in a throwaway Lua state.
 * Returns a malloc'd absolute path, or NULL after printing the error. */
static char *project_entry(void) {
    static const char script[] =
        "local config = require('luna.cmd.lib.config')\n"
        "local root = config.find('.')\n"
        "if not root then\n"
        "    return nil, 'no script and no Luna.toml in this directory or above: '\n"
        "        .. 'pass a file (luna run app.lua) or create a project (luna init)'\n"
        "end\n"
        "local project, err = config.load(root)\n"
        "if not project then return nil, err end\n"
        "return root .. '/' .. project.build.entry\n";
    lua_State *L = luaL_newstate();
    if (!L) {
        fputs("luna run: out of memory for the Lua state\n", stderr);
        return NULL;
    }
    luaL_openlibs(L);
    preload(L);
    char *entry = NULL;
    if (luaL_loadstring(L, script) != 0 || lua_pcall(L, 0, 2, 0) != 0)
        fprintf(stderr, "luna run: %s\n", lua_tostring(L, -1));
    else if (lua_isstring(L, -2))
        entry = strdup(lua_tostring(L, -2));
    else
        fprintf(stderr, "luna run: %s\n", lua_tostring(L, -1));
    lua_close(L);
    return entry;
}

/* `luna run --watch`: an embedded Lua pipeline (src/cmd/run/watch.lua). */
static int load_watch(lua_State *L, void *unused) {
    (void)unused;
    return luna_compiler_load(L, "luna.cmd.run.watch");
}

int cmd_run(int argc, const char **argv) {
    /* The watch flags come before the file (docs/specs/run-watch.md). */
    if (argc >= 1 && (strcmp(argv[0], "--watch") == 0 || strcmp(argv[0], "--clear") == 0))
        return luna_runtime_main("luna run", argc, argv, preload, load_watch, NULL);
    if (argc >= 1 && strcmp(argv[0], "--") != 0) {
        /* arg[0] = script, arg[1..] = arguments, as in lua.c. */
        return luna_runtime_main("luna", argc, argv, preload, load_script, (void *)argv[0]);
    }
    /* Project mode: `luna run` or `luna run -- <arguments>`. */
    char *entry = project_entry();
    if (!entry)
        return 1;
    int skip = argc >= 1 ? 1 : 0; /* the "--" */
    const char **args = calloc((size_t)(argc - skip + 2), sizeof(char *));
    if (!args) {
        free(entry);
        return 1;
    }
    args[0] = entry;
    for (int i = skip; i < argc; ++i)
        args[i - skip + 1] = argv[i];
    int status = luna_runtime_main("luna", argc - skip + 1, args, preload, load_script, entry);
    free(args);
    free(entry);
    return status;
}
