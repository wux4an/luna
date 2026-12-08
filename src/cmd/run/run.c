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
#include <unistd.h>
#ifdef _WIN32
#include "std/winposix.h" /* realpath */
#endif

/* @std and the internal `luna.*` modules (so the pipelines can be tested
 * with Lua scripts). */
/* The results file of the build script that ran before (`luna run` in a
 * project): its modules and files go into every state of the program,
 * threads' too, since they are made with this same preload. */
static char *build_results;

static void preload(lua_State *L) {
    luna_std_preload(L);
    luna_compiler_preload(L);
    if (build_results) {
        int top = lua_gettop(L);
        lua_getglobal(L, "require");
        lua_pushliteral(L, "luna.cmd.build.inject");
        if (lua_pcall(L, 1, 1, 0) == 0) {
            lua_getfield(L, -1, "install");
            lua_pushstring(L, build_results);
            if (lua_pcall(L, 1, 0, 0) != 0)
                fprintf(stderr, "luna: build.lua's results: %s\n", lua_tostring(L, -1));
        } else
            fprintf(stderr, "luna: build.lua's results: %s\n", lua_tostring(L, -1));
        lua_settop(L, top);
    }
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

/* The error reporter of `luna run` (internals/specs/luna-lint.md): in a Lua
 * state of its own (the program's may be broken: out of memory, a stack
 * overflow), luna.cmd.diagnostics.report prints the error with its code
 * and source line. Any failure of its own leaves the plain message. */
/* run_script's `lint = false` (luna run --no-lint): the reporter asks no
 * linter. Kept here, not in the environment, so the program never sees it. */
static int report_lint = 1;

static int report_error(const char *progname, const char *message, int while_loading, const char *root) {
    lua_State *L = luaL_newstate();
    if (!L)
        return 0;
    luaL_openlibs(L);
    preload(L);
    lua_getglobal(L, "require");
    lua_pushliteral(L, "luna.cmd.diagnostics.report");
    int ok = lua_pcall(L, 1, 1, 0) == 0;
    if (ok) {
        lua_pushstring(L, progname);
        lua_pushstring(L, message);
        lua_pushboolean(L, while_loading);
        if (root)
            lua_pushstring(L, root);
        else
            lua_pushnil(L);
        lua_pushboolean(L, report_lint);
        ok = lua_pcall(L, 5, 1, 0) == 0 && lua_toboolean(L, -1);
    }
    lua_close(L);
    return ok;
}

int luna_cmd_run_script(int argc, const char **argv) {
    /* arg[0] = script, arg[1..] = arguments, as in lua.c. */
    luna_runtime_set_reporter(report_error);
    return luna_runtime_main("luna", argc, argv, preload, load_script, (void *)argv[0]);
}

typedef struct {
    const char *chunkname;
    const char *code;
    size_t size;
    int skip_shebang;
} Inline;

/* The chunk of `luna -e` and `luna -`: modules are found from the current directory as they are from a
 * script's, and from the project's root (its dependencies), with the root-relative chunknames of any
 * module that is a file. */
static int load_inline(lua_State *L, void *data) {
    const Inline *in = (const Inline *)data;
    char *cwd = getcwd(NULL, 0);
    if (cwd) {
        char *root = luna_runtime_find_root(cwd);
        luna_runtime_use_root(L, root ? root : cwd, cwd);
        free(root);
        free(cwd);
    }
    const char *code = in->code;
    size_t size = in->size;
    if (in->skip_shebang && size > 0 && code[0] == '#') {
        /* like luaL_loadfile: the first line goes, its newline stays, so line numbers do not move */
        while (size > 0 && *code != '\n') {
            ++code;
            --size;
        }
    }
    return luaL_loadbuffer(L, code, size, in->chunkname);
}

int luna_cmd_run_inline(const char *chunkname, const char *code, size_t size, int skip_shebang, int argc,
                        const char **argv) {
    Inline in = {chunkname, code, size, skip_shebang};
    luna_runtime_set_reporter(report_error);
    return luna_runtime_main("luna", argc, argv, preload, load_inline, &in);
}

/* run_inline({flag, arguments...}, code, chunkname, skip_shebang) -> exit status: like run_script, for
 * code that is not in a file. */
static int run_inline(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    size_t size;
    const char *code = luaL_checklstring(L, 2, &size);
    const char *chunkname = luaL_checkstring(L, 3);
    int skip_shebang = lua_toboolean(L, 4);
    report_lint = 1;
    free(build_results);
    build_results = NULL;
    int argc = (int)lua_objlen(L, 1);
    if (argc < 1)
        return luaL_argerror(L, 1, "the flag is missing");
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
    int status = luna_cmd_run_inline(chunkname, code, size, skip_shebang, argc, argv);
    free(argv);
    lua_pushinteger(L, status);
    return 1;
}

/* run_script({script, arguments...}, opts?) -> exit status: the script in
 * a Lua state of its own (the command line's state stays out of its way).
 * opts.lint = false: a failure is not explained by the linter;
 * opts.build: the results file of the build script (luna.cmd.build.inject). */
static int run_script(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    report_lint = 1;
    free(build_results);
    build_results = NULL;
    if (lua_istable(L, 2)) {
        lua_getfield(L, 2, "lint");
        report_lint = !(lua_isboolean(L, -1) && !lua_toboolean(L, -1));
        lua_pop(L, 1);
        lua_getfield(L, 2, "build");
        if (lua_isstring(L, -1))
            build_results = strdup(lua_tostring(L, -1));
        lua_pop(L, 1);
    }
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
    lua_pushcfunction(L, run_inline);
    lua_setfield(L, -2, "run_inline");
}
