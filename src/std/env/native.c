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
#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <direct.h>
#include <process.h>
#include <windows.h>
#else
#include <pwd.h>
#include <sched.h>
#include <unistd.h>
#endif

#ifdef __APPLE__
#include <mach-o/dyld.h>
#endif

/* The native core of @std.env (internals/specs/std-env.md): system calls with
 * the error convention. The API, `expand` and the XDG directories are in
 * env.lua. */

#ifndef _WIN32
extern char **environ;
#endif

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
#ifdef _WIN32
    if (_putenv_s(name, value) != 0)
#else
    if (setenv(name, value, 1) != 0)
#endif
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
#ifdef _WIN32
    if (_putenv_s(name, "") != 0)
#else
    if (unsetenv(name) != 0)
#endif
        return luna_std_fail_errno(L, "env.unset", name, errno);
    lua_pushboolean(L, 1);
    return 1;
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

/* hostname() -> name | nil, message, code */
static int core_hostname(lua_State *L) {
#ifdef _WIN32
    char name[MAX_COMPUTERNAME_LENGTH + 1];
    DWORD size = sizeof(name);
    if (!GetComputerNameA(name, &size))
        return luna_std_fail(L, "env.hostname", "unknown", "GetComputerName failed (%lu)", (unsigned long)GetLastError());
#else
#ifndef HOST_NAME_MAX
#define HOST_NAME_MAX 255
#endif
    char name[HOST_NAME_MAX + 1];
    if (gethostname(name, sizeof(name)) != 0)
        return luna_std_fail_errno(L, "env.hostname", "gethostname", errno);
    name[sizeof(name) - 1] = '\0';
#endif
    lua_pushstring(L, name);
    return 1;
}

/* passwd(field, func) -> the home directory ("dir") or the user name
 * ("name") of the real user in the user database | nil, message, code */
static int core_passwd(lua_State *L) {
    const char *field = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
#ifdef _WIN32
    /* No user database: the profile's variables name the user. */
    const char *value = getenv(strcmp(field, "dir") == 0 ? "USERPROFILE" : "USERNAME");
    if (!value || !*value)
        return luna_std_fail(L, func, "not_found", "the user is not named by the environment");
    lua_pushstring(L, value);
    return 1;
#else
    struct passwd entry, *found = NULL;
    char buffer[4096];
    int err = getpwuid_r(getuid(), &entry, buffer, sizeof(buffer), &found);
    if (err)
        return luna_std_fail_errno(L, func, "user database", err);
    if (!found)
        return luna_std_fail(L, func, "not_found", "user %d is not in the user database", (int)getuid());
    lua_pushstring(L, strcmp(field, "dir") == 0 ? found->pw_dir : found->pw_name);
    return 1;
#endif
}

static int core_pid(lua_State *L) {
#ifdef _WIN32
    lua_pushinteger(L, (lua_Integer)_getpid());
#else
    lua_pushinteger(L, (lua_Integer)getpid());
#endif
    return 1;
}

/* Windows has no parent pointer in the process model luna uses: 0. */
static int core_ppid(lua_State *L) {
#ifdef _WIN32
    lua_pushinteger(L, 0);
#else
    lua_pushinteger(L, (lua_Integer)getppid());
#endif
    return 1;
}

static int core_uid(lua_State *L) {
#ifdef _WIN32
    lua_pushnumber(L, 0);
#else
    lua_pushnumber(L, (lua_Number)getuid());
#endif
    return 1;
}

static int core_gid(lua_State *L) {
#ifdef _WIN32
    lua_pushnumber(L, 0);
#else
    lua_pushnumber(L, (lua_Number)getgid());
#endif
    return 1;
}

/* executable() -> absolute path of the running executable | nil, message, code */
static int core_executable(lua_State *L) {
    char path[PATH_MAX];
#if defined(_WIN32)
    DWORD n = GetModuleFileNameA(NULL, path, sizeof(path));
    if (n == 0 || n >= sizeof(path))
        return luna_std_fail(L, "env.executable", "unknown", "GetModuleFileName failed (%lu)", (unsigned long)GetLastError());
    for (char *at = path; *at; ++at)
        if (*at == '\\')
            *at = '/';
#elif defined(__APPLE__)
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
#if defined(_WIN32)
    SYSTEM_INFO info;
    GetSystemInfo(&info);
    count = (int)info.dwNumberOfProcessors;
    if (count < 1)
        count = 1;
#else
#if defined(__linux__)
    cpu_set_t set;
    if (sched_getaffinity(0, sizeof set, &set) == 0)
        count = CPU_COUNT(&set);
#endif
    if (count < 1) {
        long online = sysconf(_SC_NPROCESSORS_ONLN);
        count = online > 0 ? (int)online : 1;
    }
#endif
    lua_pushinteger(L, count);
    return 1;
}

int luaopen_std_env_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"all", core_all},   {"chdir", core_chdir}, {"cpus", core_cpus},     {"cwd", core_cwd},
        {"executable", core_executable},
        {"gid", core_gid},   {"hostname", core_hostname}, {"passwd", core_passwd}, {"pid", core_pid},
        {"ppid", core_ppid}, {"set", core_set},     {"uid", core_uid},       {"unset", core_unset},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    lua_pushliteral(L, LUNA_OS);
    lua_setfield(L, -2, "os");
    lua_pushliteral(L, LUNA_ARCH);
    lua_setfield(L, -2, "arch");
    return 1;
}
