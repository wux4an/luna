/*
 *  ________________________________
 * / luna/src/std/cc/native.c       \
 * |                                |
 * | @std.cc: the compiler from Lua |
 * |                                |
 * | License: MPL 2.0               |
 * |                                |
 * \ Copyright (c) 2026 wux4an      /
 *  --------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/os.h"
#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <limits.h>
#include <spawn.h>
#include <string.h>
#include <sys/wait.h>

extern char **environ;

/* cc.run(argv) -> exit code
 *
 * Runs `luna <argv...>` as a separate process, e.g.
 *   cc.run({"cc", "-O2", "main.c", "-o", "main"})
 * It is the backend's C API mirrored 1:1. A separate process for the same
 * reason as the -cc1 jobs: LLVM has global state and does not reset well
 * inside a long-lived interpreter. */
static int cc_run(lua_State *L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    int n = (int)lua_objlen(L, 1);
    luaL_argcheck(L, n > 0, 1, "empty argv");

    /* Userdata: the GC frees it even if luaL_checkstring raises an error. The
     * strings stay alive because the table references them. */
    const char **argv = lua_newuserdata(L, sizeof(*argv) * (size_t)(n + 2));
    argv[0] = "luna";
    for (int i = 1; i <= n; ++i) {
        lua_rawgeti(L, 1, i);
        argv[i] = luaL_checkstring(L, -1);
        lua_pop(L, 1);
    }
    argv[n + 1] = NULL;

    pid_t pid;
    char self[PATH_MAX];
    if (luna_os_executable(self, sizeof self) != 0) {
        lua_pushnil(L);
        lua_pushstring(L, strerror(errno));
        return 2;
    }
    int err = posix_spawn(&pid, self, NULL, NULL, (char *const *)argv, environ);
    if (err != 0) {
        lua_pushnil(L);
        lua_pushstring(L, strerror(err));
        return 2;
    }

    int status;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) {
            lua_pushnil(L);
            lua_pushstring(L, strerror(errno));
            return 2;
        }
    }
    lua_pushinteger(L, WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status));
    return 1;
}

int luaopen_std_cc(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"run", cc_run},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
