/*
 *  ______________________________________
 * / luna/src/std/env/env_windows.c       \
 * |                                      |
 * | @std.env on Windows: the environment |
 * | block                                |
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

#include "std/errors.h"
#include "std/os.h"
#include "std/std.h"
#include "env.h"

#include "lauxlib.h"

#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>

#include <direct.h>
#include <process.h>
#include <windows.h>
#include <userenv.h>

/* The environment of a Windows process is the block Win32 keeps, UTF-16, and it may hold an empty value (the C
 * library's copy cannot: `_putenv("X=")` removes X). `win_set` writes both, the block last, so an empty value lives
 * there; `get` and `all` read the block (`getenv` would miss what only the block holds). */
static wchar_t *win_wide(const char *text) {
    int count = MultiByteToWideChar(CP_UTF8, 0, text, -1, NULL, 0);
    wchar_t *wide = count > 0 ? (wchar_t *)malloc((size_t)count * sizeof(wchar_t)) : NULL;
    if (wide)
        MultiByteToWideChar(CP_UTF8, 0, text, -1, wide, count);
    return wide;
}

static char *win_narrow(const wchar_t *wide, size_t length) {
    int count = WideCharToMultiByte(CP_UTF8, 0, wide, (int)length, NULL, 0, NULL, NULL);
    char *text = (char *)malloc((size_t)count + 1);
    if (text) {
        WideCharToMultiByte(CP_UTF8, 0, wide, (int)length, text, count, NULL, NULL);
        text[count] = '\0';
    }
    return text;
}

static int win_set(const char *name, const char *value) {
    wchar_t *wide_name = win_wide(name);
    wchar_t *wide_value = value ? win_wide(value) : NULL;
    if (!wide_name || (value && !wide_value)) {
        free(wide_name);
        free(wide_value);
        errno = ENOMEM;
        return -1;
    }
    /* (the C library's copy: an empty or absent value removes the name there) */
    _wputenv_s(wide_name, value && *value ? wide_value : L"");
    BOOL ok = SetEnvironmentVariableW(wide_name, wide_value);
    free(wide_name);
    free(wide_value);
    if (!ok) {
        errno = EINVAL;
        return -1;
    }
    return 0;
}


int luna_env_put(const char *name, const char *value) {
    return win_set(name, value);
}

/* get(name) -> value | nil: through the block, so an empty value is a value. */
static int core_get(lua_State *L) {
    wchar_t *wide_name = win_wide(luaL_checkstring(L, 1));
    if (!wide_name)
        return luaL_error(L, "out of memory");
    DWORD size = GetEnvironmentVariableW(wide_name, NULL, 0);
    if (size == 0) {
        DWORD error = GetLastError();
        free(wide_name);
        if (error == ERROR_ENVVAR_NOT_FOUND) {
            lua_pushnil(L);
        } else {
            lua_pushliteral(L, "");
        }
        return 1;
    }
    wchar_t *wide_value = (wchar_t *)malloc((size_t)size * sizeof(wchar_t));
    DWORD got = wide_value ? GetEnvironmentVariableW(wide_name, wide_value, size) : 0;
    free(wide_name);
    if (!wide_value || got >= size) {
        free(wide_value);
        lua_pushnil(L);
        return 1;
    }
    char *text = win_narrow(wide_value, got);
    free(wide_value);
    if (!text)
        return luaL_error(L, "out of memory");
    lua_pushlstring(L, text, strlen(text));
    free(text);
    return 1;
}

/* all() -> {name = value} */
static int core_all(lua_State *L) {
    lua_newtable(L);
    wchar_t *block = GetEnvironmentStringsW();
    if (!block)
        return 1;
    for (const wchar_t *entry = block; *entry; entry += wcslen(entry) + 1) {
        const wchar_t *equals = wcschr(entry, L'=');
        if (!equals || equals == entry) /* (`=C:=C:\dir`: the drives' directories are not variables) */
            continue;
        char *name = win_narrow(entry, (size_t)(equals - entry));
        char *value = win_narrow(equals + 1, wcslen(equals + 1));
        if (name && value) {
            lua_pushstring(L, name);
            lua_pushstring(L, value);
            lua_rawset(L, -3);
        }
        free(name);
        free(value);
    }
    FreeEnvironmentStringsW(block);
    return 1;
}

/* hostname() -> name | nil, message, code */
static int core_hostname(lua_State *L) {
    char name[MAX_COMPUTERNAME_LENGTH + 1];
    DWORD size = sizeof(name);
    if (!GetComputerNameA(name, &size))
        return luna_std_fail(L, "env.hostname", "unknown", "GetComputerName failed (%lu)", (unsigned long)GetLastError());
    lua_pushstring(L, name);
    return 1;
}

/* passwd(field, func) -> the home directory ("dir") or the user name
 * ("name") of the real user | nil, message, code */
static int core_passwd(lua_State *L) {
    const char *field = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    /* No user database: the profile's variables name the user, and the account's own profile answers without them. */
    const char *value = getenv(strcmp(field, "dir") == 0 ? "USERPROFILE" : "USERNAME");
    if (value && *value) {
        lua_pushstring(L, value);
        return 1;
    }
    wchar_t wide[1024];
    DWORD size = (DWORD)(sizeof wide / sizeof wide[0]);
    int found = 0;
    if (strcmp(field, "dir") == 0) {
        HANDLE token;
        if (OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) {
            found = GetUserProfileDirectoryW(token, wide, &size);
            CloseHandle(token);
        }
    } else {
        found = GetUserNameW(wide, &size);
    }
    if (!found)
        return luna_std_fail(L, func, "not_found", "the user is not named by the environment");
    char *text = win_narrow(wide, wcslen(wide));
    if (!text)
        return luaL_error(L, "out of memory");
    if (strcmp(field, "dir") == 0)
        for (char *at = text; *at; ++at)
            if (*at == '\\')
                *at = '/';
    lua_pushstring(L, text);
    free(text);
    return 1;
}

static int core_pid(lua_State *L) {
    lua_pushinteger(L, (lua_Integer)_getpid());
    return 1;
}

/* Windows has no parent pointer in the process model luna uses: 0. */
static int core_ppid(lua_State *L) {
    lua_pushinteger(L, 0);
    return 1;
}

static int core_uid(lua_State *L) {
    lua_pushnumber(L, 0);
    return 1;
}

static int core_gid(lua_State *L) {
    lua_pushnumber(L, 0);
    return 1;
}

/* executable() -> absolute path of the running executable | nil, message, code */
static int core_executable(lua_State *L) {
    char path[PATH_MAX];
    if (luna_os_executable(path, sizeof(path)) != 0)
        return luna_std_fail(L, "env.executable", "unknown", "GetModuleFileName failed (%lu)", (unsigned long)GetLastError());
    lua_pushstring(L, path);
    return 1;
}

/* cpus() -> the processors the system has, at least 1. */
static int core_cpus(lua_State *L) {
    int count = 0;
    SYSTEM_INFO info;
    GetSystemInfo(&info);
    count = (int)info.dwNumberOfProcessors;
    if (count < 1)
        count = 1;
    lua_pushinteger(L, count);
    return 1;
}

void luna_env_register(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"all", core_all},   {"cpus", core_cpus}, {"executable", core_executable}, {"get", core_get},
        {"gid", core_gid},   {"hostname", core_hostname}, {"passwd", core_passwd}, {"pid", core_pid},
        {"ppid", core_ppid}, {"uid", core_uid}, {NULL, NULL},
    };
    luaL_register(L, NULL, functions);
}
