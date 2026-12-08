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
#include <string.h>
#ifdef _WIN32
#include <stdlib.h>
#include <windows.h>
#else
#include <spawn.h>
#include <sys/wait.h>

extern char **environ;
#endif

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

#ifdef _WIN32
    /* One command line, each argument quoted for the C runtime's parser. */
    size_t total = 1;
    for (int i = 0; i <= n; ++i)
        total += 2 * strlen(argv[i]) + 3;
    char *line = malloc(total), *at = line;
    char self_path[PATH_MAX];
    if (!line || luna_os_executable(self_path, sizeof self_path) != 0) {
        free(line);
        lua_pushnil(L);
        lua_pushstring(L, strerror(errno));
        return 2;
    }
    for (int i = 0; i <= n; ++i) {
        if (i)
            *at++ = ' ';
        *at++ = '"';
        for (const char *p = argv[i];; ++p) {
            size_t slashes = 0;
            while (*p == '\\') {
                ++slashes;
                ++p;
            }
            if (!*p) {
                for (size_t k = 0; k < slashes * 2; ++k)
                    *at++ = '\\';
                break;
            }
            for (size_t k = 0; k < (*p == '"' ? slashes * 2 + 1 : slashes); ++k)
                *at++ = '\\';
            *at++ = *p;
        }
        *at++ = '"';
    }
    *at = 0;
    int wide = MultiByteToWideChar(CP_UTF8, 0, line, -1, NULL, 0);
    int wide_self = MultiByteToWideChar(CP_UTF8, 0, self_path, -1, NULL, 0);
    wchar_t *wline = malloc(sizeof(wchar_t) * (size_t)wide), *wself = malloc(sizeof(wchar_t) * (size_t)wide_self);
    if (!wline || !wself) {
        free(line);
        free(wline);
        free(wself);
        lua_pushnil(L);
        lua_pushstring(L, strerror(ENOMEM));
        return 2;
    }
    MultiByteToWideChar(CP_UTF8, 0, line, -1, wline, wide);
    MultiByteToWideChar(CP_UTF8, 0, self_path, -1, wself, wide_self);
    STARTUPINFOW startup;
    PROCESS_INFORMATION info;
    memset(&startup, 0, sizeof startup);
    startup.cb = sizeof startup;
    BOOL made = CreateProcessW(wself, wline, NULL, NULL, TRUE, 0, NULL, NULL, &startup, &info);
    free(line);
    free(wline);
    free(wself);
    if (!made) {
        lua_pushnil(L);
        lua_pushstring(L, "cannot start luna");
        return 2;
    }
    WaitForSingleObject(info.hProcess, INFINITE);
    DWORD code = 1;
    GetExitCodeProcess(info.hProcess, &code);
    CloseHandle(info.hProcess);
    CloseHandle(info.hThread);
    lua_pushinteger(L, (lua_Integer)code);
    return 1;
#else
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
#endif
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
