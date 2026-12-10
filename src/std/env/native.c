/*
 *  ______________________________________
 * / luna/src/std/env/native.c            \
 * |                                      |
 * | @std.env: native core (system calls) |
 * |                                      |
 * | License: MPL 2.0                     |
 * |                                      |
 * \ Copyright (c) 2026 wux4an            /
 *  --------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#define _GNU_SOURCE /* environ */

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"
#include "env.h"

#include "lauxlib.h"

#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <direct.h>
#include <windows.h>
#include "std/winfs.h" /* chdir and getcwd with UTF-8 names */
#else
#include <unistd.h>
#endif

/* The native core of @std.env (internals/specs/std-env.md): system calls with
 * the error convention. The API, `expand` and the XDG directories are in
 * env.lua. */

/* The platform this code was compiled for: the target of a binary, luna's
 * own platform under `luna run`. Names as `luna build --target` uses them. */
#if defined(__linux__)
#define LUNA_OS "linux"
#elif defined(__APPLE__)
#define LUNA_OS "macos"
#elif defined(_WIN32)
#define LUNA_OS "windows"
#else
#error "unsupported operating system"
#endif
#if defined(__x86_64__)
#define LUNA_ARCH "amd64"
#elif defined(__aarch64__)
#define LUNA_ARCH "arm64"
#elif defined(__riscv) && __riscv_xlen == 64
#define LUNA_ARCH "rv64"
#else
#error "unsupported architecture"
#endif

/* A variable name: not empty, without '=' or NUL. */
static int valid_name(const char *name, size_t size) {
    return size > 0 && !memchr(name, '=', size) && strlen(name) == size;
}

/* set(name, value) -> true | nil, message, code */
static int core_set(lua_State *L) {
    size_t name_size, value_size;
    const char *name = luaL_checklstring(L, 1, &name_size);
    const char *value = luaL_checklstring(L, 2, &value_size);
    if (!valid_name(name, name_size))
        return luna_std_fail(L, "env.set", "invalid", "invalid variable name \"%s\"", name);
    if (strlen(value) != value_size)
        return luna_std_fail(L, "env.set", "invalid", "%s: the value contains a NUL byte", name);
    if (luna_env_put(name, value) != 0)
        return luna_std_fail_errno(L, "env.set", name, errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* unset(name) -> true | nil, message, code */
static int core_unset(lua_State *L) {
    size_t size;
    const char *name = luaL_checklstring(L, 1, &size);
    if (!valid_name(name, size))
        return luna_std_fail(L, "env.unset", "invalid", "invalid variable name \"%s\"", name);
    if (luna_env_put(name, NULL) != 0)
        return luna_std_fail_errno(L, "env.unset", name, errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* cwd() -> absolute path | nil, message, code */
static int core_cwd(lua_State *L) {
    char *cwd = getcwd(NULL, 0);
    if (!cwd)
        return luna_std_fail_errno(L, "env.cwd", ".", errno);
#ifdef _WIN32
    for (char *at = cwd; *at; ++at)
        if (*at == '\\')
            *at = '/';
#endif
    lua_pushstring(L, cwd);
    free(cwd);
    return 1;
}

/* chdir(dir) -> true | nil, message, code */
static int core_chdir(lua_State *L) {
    const char *dir = luaL_checkstring(L, 1);
    if (chdir(dir) != 0)
        return luna_std_fail_errno(L, "env.chdir", dir, errno);
    lua_pushboolean(L, 1);
    return 1;
}

int luaopen_std_env_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"chdir", core_chdir},
        {"cwd", core_cwd},
        {"set", core_set},
        {"unset", core_unset},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    luna_env_register(L);
    lua_pushliteral(L, LUNA_OS);
    lua_setfield(L, -2, "os");
    lua_pushliteral(L, LUNA_ARCH);
    lua_setfield(L, -2, "arch");
    return 1;
}
