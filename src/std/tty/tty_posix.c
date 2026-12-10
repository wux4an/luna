/*
 *  ___________________________________
 * / luna/src/std/tty/native.c         \
 * |                                   |
 * | @std.tty core: termios, sizes and |
 * | reading keys                      |
 * |                                   |
 * | License: MPL 2.0                  |
 * |                                   |
 * \ Copyright (c) 2026 wux4an         /
 *  -----------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef _WIN32
#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"

#include <errno.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>

/* A stream as a descriptor: a number, or one of Lua's io files. (@std.fs
 * files are turned into numbers by the Lua part, with file:fd().) */
static int check_fd(lua_State *L, int index) {
    if (lua_type(L, index) == LUA_TNUMBER)
        return (int)lua_tointeger(L, index);
    FILE **file = luaL_checkudata(L, index, LUA_FILEHANDLE);
    if (!*file)
        luaL_argerror(L, index, "the file is closed");
    return fileno(*file);
}

static int not_terminal(lua_State *L, const char *func, int fd) {
    return luna_std_fail(L, func, "not_terminal", "descriptor %d is not a terminal", fd);
}

/* fd(stream) -> descriptor */
static int c_fd(lua_State *L) {
    lua_pushinteger(L, check_fd(L, 1));
    return 1;
}

/* isatty(stream) -> boolean */
static int c_isatty(lua_State *L) {
    lua_pushboolean(L, isatty(check_fd(L, 1)));
    return 1;
}

/* size(stream) -> columns, rows | nil, message, "not_terminal" */
static int c_size(lua_State *L) {
    int fd = check_fd(L, 1);
    struct winsize size;
    if (ioctl(fd, TIOCGWINSZ, &size) != 0 || size.ws_col == 0)
        return not_terminal(L, "tty.size", fd);
    lua_pushinteger(L, size.ws_col);
    lua_pushinteger(L, size.ws_row);
    return 2;
}

/* getattr(stream) -> the terminal's settings (opaque string) | nil,
 * message, "not_terminal" */
static int c_getattr(lua_State *L) {
    int fd = check_fd(L, 1);
    struct termios settings;
    if (tcgetattr(fd, &settings) != 0)
        return not_terminal(L, "tty.raw", fd);
    lua_pushlstring(L, (const char *)&settings, sizeof settings);
    return 1;
}

/* setattr(stream, settings) -> true | nil, message, code */
static int c_setattr(lua_State *L) {
    int fd = check_fd(L, 1);
    size_t length;
    const char *data = luaL_checklstring(L, 2, &length);
    struct termios settings;
    if (length != sizeof settings)
        return luaL_argerror(L, 2, "not terminal settings");
    memcpy(&settings, data, sizeof settings);
    while (tcsetattr(fd, TCSADRAIN, &settings) != 0) {
        if (errno != EINTR)
            return luna_std_fail_errno(L, "tty.raw", "tcsetattr", errno);
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* makeraw(stream) -> true | nil, message, code. Input byte by byte, no
 * echo, no signals from keys (Ctrl-C is a key), no flow control, no CR to
 * NL; output processing stays (a "\n" still starts a new line). */
static int c_makeraw(lua_State *L) {
    int fd = check_fd(L, 1);
    struct termios settings;
    if (tcgetattr(fd, &settings) != 0)
        return not_terminal(L, "tty.raw", fd);
    settings.c_iflag &= ~(tcflag_t)(BRKINT | ICRNL | INPCK | ISTRIP | IXON);
    settings.c_cflag |= CS8;
    settings.c_lflag &= ~(tcflag_t)(ECHO | ICANON | IEXTEN | ISIG);
    settings.c_cc[VMIN] = 1;
    settings.c_cc[VTIME] = 0;
    while (tcsetattr(fd, TCSADRAIN, &settings) != 0) {
        if (errno != EINTR)
            return luna_std_fail_errno(L, "tty.raw", "tcsetattr", errno);
    }
    lua_pushboolean(L, 1);
    return 1;
}

static int wait_readable(int fd, int timeout_ms) {
    struct pollfd p = {.fd = fd, .events = POLLIN};
    int n;
    while ((n = poll(&p, 1, timeout_ms)) < 0 && errno == EINTR) {
    }
    return n;
}

/* read(stream, timeout_ms) -> bytes | false (timeout) | nil, message,
 * code. Waits for a byte (timeout_ms < 0: forever), then takes what else
 * arrived with it: an escape sequence comes in one burst, and its bytes
 * are given a short time (ESCAPE_MS) to arrive. */
#define ESCAPE_MS 30
static int c_read(lua_State *L) {
    int fd = check_fd(L, 1);
    int timeout_ms = (int)luaL_checkinteger(L, 2);
    int ready = wait_readable(fd, timeout_ms);
    if (ready < 0)
        return luna_std_fail_errno(L, "tty.read_key", "poll", errno);
    if (ready == 0) {
        lua_pushboolean(L, 0);
        return 1;
    }
    char buffer[256];
    ssize_t n;
    while ((n = read(fd, buffer, sizeof buffer)) < 0 && errno == EINTR) {
    }
    if (n < 0)
        return luna_std_fail_errno(L, "tty.read_key", "read", errno);
    if (n == 0)
        return luna_std_fail(L, "tty.read_key", "closed", "end of input");
    /* A lone ESC may be the start of a sequence still on its way. */
    if (n == 1 && buffer[0] == '\x1b' && wait_readable(fd, ESCAPE_MS) > 0) {
        ssize_t more;
        while ((more = read(fd, buffer + 1, sizeof buffer - 1)) < 0 && errno == EINTR) {
        }
        if (more > 0)
            n += more;
    }
    lua_pushlstring(L, buffer, (size_t)n);
    return 1;
}

int luaopen_std_tty_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"fd", c_fd},           {"isatty", c_isatty},   {"size", c_size}, {"getattr", c_getattr},
        {"setattr", c_setattr}, {"makeraw", c_makeraw}, {"read", c_read}, {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
#endif /* !_WIN32: win32.c */
