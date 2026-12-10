/*
 *  ________________________________________
 * / luna/tty/tty_windows.c                 \
 * |                                        |
 * | @std.tty on Windows: console modes and |
 * | key events                             |
 * |                                        |
 * | License: MPL 2.0                       |
 * |                                        |
 * \ Copyright (c) 2026 wux4an              /
 *  ----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */



#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"

#include <errno.h>
#include <io.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <windows.h>

#ifndef ENABLE_VIRTUAL_TERMINAL_PROCESSING
#define ENABLE_VIRTUAL_TERMINAL_PROCESSING 0x0004
#endif
#ifndef ENABLE_VIRTUAL_TERMINAL_INPUT
#define ENABLE_VIRTUAL_TERMINAL_INPUT 0x0200
#endif

/* @std.tty on Windows (internals/specs/release-pipeline.md, phase 5b, stage 2): the console API. Descriptors are the C
 * runtime's (0, 1 and 2, or an fd of a file); a terminal is a console handle. Output turns ANSI sequences on
 * (virtual terminal processing) and the console to UTF-8 the first time it is looked at; raw input is the console's
 * virtual terminal input, read as key events and handed on as UTF-8 bytes. */

static int check_fd(lua_State *L, int index) {
    if (lua_type(L, index) == LUA_TNUMBER)
        return (int)lua_tointeger(L, index);
    FILE **file = luaL_checkudata(L, index, LUA_FILEHANDLE);
    if (!*file)
        luaL_argerror(L, index, "the file is closed");
    return _fileno(*file);
}

static HANDLE handle_of(int fd) {
    return (HANDLE)_get_osfhandle(fd);
}

static int is_console(int fd, DWORD *mode) {
    HANDLE h = handle_of(fd);
    return h != INVALID_HANDLE_VALUE && GetConsoleMode(h, mode);
}

static int not_terminal(lua_State *L, const char *func, int fd) {
    return luna_std_fail(L, func, "not_terminal", "descriptor %d is not a terminal", fd);
}

static void prepare_output(int fd, DWORD mode) {
    static int done;
    if (fd == 1 || fd == 2) {
        SetConsoleMode(handle_of(fd), mode | ENABLE_VIRTUAL_TERMINAL_PROCESSING | 0x0001);
        if (!done) {
            SetConsoleOutputCP(CP_UTF8);
            done = 1;
        }
    }
}

static int c_fd(lua_State *L) {
    lua_pushinteger(L, check_fd(L, 1));
    return 1;
}

static int c_isatty(lua_State *L) {
    int fd = check_fd(L, 1);
    DWORD mode;
    int yes = is_console(fd, &mode);
    if (yes && (fd == 1 || fd == 2))
        prepare_output(fd, mode);
    lua_pushboolean(L, yes);
    return 1;
}

static int c_size(lua_State *L) {
    int fd = check_fd(L, 1);
    DWORD mode;
    CONSOLE_SCREEN_BUFFER_INFO info;
    if (!is_console(fd, &mode) || !GetConsoleScreenBufferInfo(handle_of(fd), &info))
        return not_terminal(L, "tty.size", fd);
    lua_pushinteger(L, info.srWindow.Right - info.srWindow.Left + 1);
    lua_pushinteger(L, info.srWindow.Bottom - info.srWindow.Top + 1);
    return 2;
}

static int c_getattr(lua_State *L) {
    int fd = check_fd(L, 1);
    DWORD mode;
    if (!is_console(fd, &mode))
        return not_terminal(L, "tty.raw", fd);
    lua_pushlstring(L, (const char *)&mode, sizeof mode);
    return 1;
}

static int c_setattr(lua_State *L) {
    int fd = check_fd(L, 1);
    size_t length;
    const char *data = luaL_checklstring(L, 2, &length);
    DWORD mode;
    if (length != sizeof mode)
        return luaL_argerror(L, 2, "not terminal settings");
    memcpy(&mode, data, sizeof mode);
    if (!SetConsoleMode(handle_of(fd), mode))
        return luna_std_fail_errno(L, "tty.raw", "SetConsoleMode", EIO);
    lua_pushboolean(L, 1);
    return 1;
}

static int c_makeraw(lua_State *L) {
    int fd = check_fd(L, 1);
    DWORD mode;
    if (!is_console(fd, &mode))
        return not_terminal(L, "tty.raw", fd);
    mode &= ~(DWORD)(ENABLE_ECHO_INPUT | ENABLE_LINE_INPUT | ENABLE_PROCESSED_INPUT);
    mode |= ENABLE_VIRTUAL_TERMINAL_INPUT;
    if (!SetConsoleMode(handle_of(fd), mode))
        return luna_std_fail_errno(L, "tty.raw", "SetConsoleMode", EIO);
    SetConsoleCP(CP_UTF8);
    lua_pushboolean(L, 1);
    return 1;
}

/* Waits for something to read: 1 ready, 0 timeout. A console is waitable; a pipe or file is looked at. */
static int wait_readable(int fd, int timeout_ms) {
    HANDLE h = handle_of(fd);
    DWORD mode;
    if (GetConsoleMode(h, &mode)) {
        for (;;) {
            DWORD events = 0;
            if (WaitForSingleObject(h, timeout_ms < 0 ? INFINITE : (DWORD)timeout_ms) != WAIT_OBJECT_0)
                return 0;
            if (GetNumberOfConsoleInputEvents(h, &events) && events > 0)
                return 1;
            if (timeout_ms >= 0)
                return 0;
        }
    }
    DWORD waited = 0;
    for (;;) {
        DWORD available = 0;
        if (GetFileType(h) != FILE_TYPE_PIPE || !PeekNamedPipe(h, NULL, 0, NULL, &available, NULL) || available > 0)
            return 1;
        if (timeout_ms >= 0 && waited >= (DWORD)timeout_ms)
            return 0;
        Sleep(2);
        waited += 2;
    }
}

static size_t utf8_put(char *out, unsigned long code) {
    if (code < 0x80) {
        out[0] = (char)code;
        return 1;
    }
    if (code < 0x800) {
        out[0] = (char)(0xC0 | (code >> 6));
        out[1] = (char)(0x80 | (code & 0x3F));
        return 2;
    }
    if (code < 0x10000) {
        out[0] = (char)(0xE0 | (code >> 12));
        out[1] = (char)(0x80 | ((code >> 6) & 0x3F));
        out[2] = (char)(0x80 | (code & 0x3F));
        return 3;
    }
    out[0] = (char)(0xF0 | (code >> 18));
    out[1] = (char)(0x80 | ((code >> 12) & 0x3F));
    out[2] = (char)(0x80 | ((code >> 6) & 0x3F));
    out[3] = (char)(0x80 | (code & 0x3F));
    return 4;
}

/* Takes the key events that are there as bytes (a console; other events are dropped). */
static size_t read_console(HANDLE h, char *buffer, size_t size) {
    INPUT_RECORD records[64];
    DWORD count = 0;
    size_t used = 0;
    unsigned long high = 0;
    if (!ReadConsoleInputW(h, records, 64, &count))
        return 0;
    for (DWORD i = 0; i < count && used + 4 < size; ++i) {
        if (records[i].EventType != KEY_EVENT || !records[i].Event.KeyEvent.bKeyDown)
            continue;
        unsigned long c = records[i].Event.KeyEvent.uChar.UnicodeChar;
        if (c == 0)
            continue;
        if (c >= 0xD800 && c < 0xDC00) {
            high = c;
            continue;
        }
        if (c >= 0xDC00 && c < 0xE000 && high) {
            c = 0x10000 + ((high - 0xD800) << 10) + (c - 0xDC00);
            high = 0;
        }
        used += utf8_put(buffer + used, c);
    }
    return used;
}

static int c_read(lua_State *L) {
    int fd = check_fd(L, 1);
    int timeout_ms = (int)luaL_checkinteger(L, 2);
    if (!wait_readable(fd, timeout_ms)) {
        lua_pushboolean(L, 0);
        return 1;
    }
    HANDLE h = handle_of(fd);
    char buffer[256];
    size_t n = 0;
    DWORD mode;
    if (GetConsoleMode(h, &mode)) {
        n = read_console(h, buffer, sizeof buffer);
        if (n == 0) {
            lua_pushboolean(L, 0); /* only non-key events: nothing to hand on */
            return 1;
        }
        if (n == 1 && buffer[0] == '\x1b' && wait_readable(fd, 30)) {
            n += read_console(h, buffer + 1, sizeof buffer - 1);
        }
    } else {
        DWORD got = 0;
        if (!ReadFile(h, buffer, sizeof buffer, &got, NULL) || got == 0)
            return luna_std_fail(L, "tty.read_key", "closed", "end of input");
        n = got;
    }
    lua_pushlstring(L, buffer, n);
    return 1;
}

int luna_tty_core_open(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"fd", c_fd},           {"isatty", c_isatty},   {"size", c_size}, {"getattr", c_getattr},
        {"setattr", c_setattr}, {"makeraw", c_makeraw}, {"read", c_read}, {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}

