/*
 *  ______________________________
 * / luna/src/std/env/env_posix.c \
 * |                              |
 * | @std.env on Linux and macOS  |
 * |                              |
 * | License: MPL 2.0             |
 * |                              |
 * \ Copyright (c) 2026 wux4an    /
 *  ------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#define _GNU_SOURCE /* environ, sched_getaffinity */

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"
#include "env.h"

#include "lauxlib.h"

#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <pwd.h>
#include <sched.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach-o/dyld.h>
#endif

extern char **environ;

int luna_env_put(const char *name, const char *value) {
    return value ? setenv(name, value, 1) : unsetenv(name);
}

/* all() -> {name = value} */
static int core_all(lua_State *L) {
    lua_newtable(L);
    for (char **entry = environ; entry && *entry; ++entry) {
        const char *equals = strchr(*entry, '=');
        if (!equals || equals == *entry)
            continue;
        lua_pushlstring(L, *entry, (size_t)(equals - *entry));
        lua_pushstring(L, equals + 1);
        lua_rawset(L, -3);
    }
    return 1;
}

/* hostname() -> name | nil, message, code */
static int core_hostname(lua_State *L) {
#ifndef HOST_NAME_MAX
#define HOST_NAME_MAX 255
#endif
    char name[HOST_NAME_MAX + 1];
    if (gethostname(name, sizeof(name)) != 0)
        return luna_std_fail_errno(L, "env.hostname", "gethostname", errno);
    name[sizeof(name) - 1] = '\0';
    lua_pushstring(L, name);
    return 1;
}

/* passwd(field, func) -> the home directory ("dir") or the user name
 * ("name") of the real user in the user database | nil, message, code */
static int core_passwd(lua_State *L) {
    const char *field = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    struct passwd entry, *found = NULL;
    char buffer[4096];
    int err = getpwuid_r(getuid(), &entry, buffer, sizeof(buffer), &found);
    if (err)
        return luna_std_fail_errno(L, func, "user database", err);
    if (!found)
        return luna_std_fail(L, func, "not_found", "user %d is not in the user database", (int)getuid());
    lua_pushstring(L, strcmp(field, "dir") == 0 ? found->pw_dir : found->pw_name);
    return 1;
}

static int core_pid(lua_State *L) {
    lua_pushinteger(L, (lua_Integer)getpid());
    return 1;
}

static int core_ppid(lua_State *L) {
    lua_pushinteger(L, (lua_Integer)getppid());
    return 1;
}

static int core_uid(lua_State *L) {
    lua_pushnumber(L, (lua_Number)getuid());
    return 1;
}

static int core_gid(lua_State *L) {
    lua_pushnumber(L, (lua_Number)getgid());
    return 1;
}

/* executable() -> absolute path of the running executable | nil, message, code */
static int core_executable(lua_State *L) {
    char path[PATH_MAX];
#if defined(__APPLE__)
    char raw[PATH_MAX];
    uint32_t size = sizeof(raw);
    if (_NSGetExecutablePath(raw, &size) != 0 || !realpath(raw, path))
        return luna_std_fail_errno(L, "env.executable", "_NSGetExecutablePath", errno ? errno : EIO);
#else
    ssize_t n = readlink("/proc/self/exe", path, sizeof(path) - 1);
    if (n < 0)
        return luna_std_fail_errno(L, "env.executable", "/proc/self/exe", errno);
    path[n] = '\0';
#endif
    lua_pushstring(L, path);
    return 1;
}

/* cpus() -> the processors this process may run on (its affinity: a
 * container or taskset limits it), at least 1. */
static int core_cpus(lua_State *L) {
    int count = 0;
#if defined(__linux__)
    cpu_set_t set;
    if (sched_getaffinity(0, sizeof set, &set) == 0)
        count = CPU_COUNT(&set);
#endif
    if (count < 1) {
        long online = sysconf(_SC_NPROCESSORS_ONLN);
        count = online > 0 ? (int)online : 1;
    }
    lua_pushinteger(L, count);
    return 1;
}

void luna_env_register(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"all", core_all},   {"cpus", core_cpus}, {"executable", core_executable},
        {"gid", core_gid},   {"hostname", core_hostname}, {"passwd", core_passwd}, {"pid", core_pid},
        {"ppid", core_ppid}, {"uid", core_uid}, {NULL, NULL},
    };
    luaL_register(L, NULL, functions);
}
