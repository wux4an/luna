/*
 *  _________________________________
 * / luna/src/std/fs/watch_windows.c \
 * |                                 |
 * | @std.fs.watch on Windows:       |
 * | ReadDirectoryChangesW           |
 * |                                 |
 * | License: MPL 2.0                |
 * |                                 |
 * \ Copyright (c) 2026 wux4an       /
 *  ---------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/errors.h"
#include "std/os.h"
#include "std/winposix.h"
#include "std/std.h"
#include "core.h"

#include "lauxlib.h"

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>
#include "std/winfs.h" /* last: on Windows it takes over open, stat, mkdir... (UTF-8 names, POSIX answers) */

/* ReadDirectoryChangesW, for fs.watch: one overlapped read per watched directory, all signalling one event that
 * @std.async can wait on (`fd`). Like inotify here it is only a wake-up: fs.lua rescans what it watches. */
#define NOTIFY_TYPE "std.fs.notify"
#define WATCH_BYTES 65536
#define WATCH_FILTER                                                                                             \
    (FILE_NOTIFY_CHANGE_FILE_NAME | FILE_NOTIFY_CHANGE_DIR_NAME | FILE_NOTIFY_CHANGE_ATTRIBUTES |               \
     FILE_NOTIFY_CHANGE_SIZE | FILE_NOTIFY_CHANGE_LAST_WRITE | FILE_NOTIFY_CHANGE_CREATION)

typedef struct {
    HANDLE dir;
    OVERLAPPED overlapped;
    DWORD *buffer;
    int id;
    int armed; /* a read is pending (or completed and not yet taken) */
} Watch;

typedef struct {
    HANDLE event; /* NULL once closed */
    Watch **watches;
    int count;
    int capacity;
    int next;
} Notify;

static Notify *check_notify(lua_State *L) {
    Notify *n = (Notify *)luaL_checkudata(L, 1, NOTIFY_TYPE);
    if (!n->event)
        luaL_error(L, "attempt to use a closed watcher");
    return n;
}

static int watch_arm(Notify *n, Watch *w) {
    memset(&w->overlapped, 0, sizeof w->overlapped);
    w->overlapped.hEvent = n->event;
    w->armed = ReadDirectoryChangesW(w->dir, w->buffer, WATCH_BYTES, FALSE, WATCH_FILTER, NULL, &w->overlapped, NULL);
    return w->armed;
}

/* Cancels the pending read and waits until the system is done with the buffer (a shared event cannot be waited on for
 * that: another watch may have set it), then frees everything. A read that never completes keeps its buffer. */
static void watch_free(Watch *w) {
    int released = 1;
    if (w->armed) {
        CancelIoEx(w->dir, &w->overlapped);
        for (int tries = 0; !HasOverlappedIoCompleted(&w->overlapped); ++tries) {
            if (tries > 2000) {
                released = 0;
                break;
            }
            Sleep(1);
        }
    }
    CloseHandle(w->dir);
    if (released)
        free(w->buffer);
    free(w);
}

/* notify() -> handle | nil, message, code */
int luna_fs_notify(lua_State *L) {
    HANDLE event = CreateEventW(NULL, TRUE, FALSE, NULL);
    if (!event)
        return luna_std_fail_errno(L, "fs.watch", "ReadDirectoryChangesW", ENOMEM);
    Notify *n = (Notify *)lua_newuserdata(L, sizeof(Notify));
    memset(n, 0, sizeof *n);
    n->event = event;
    n->next = 1;
    luaL_getmetatable(L, NOTIFY_TYPE);
    lua_setmetatable(L, -2);
    return 1;
}

/* handle:add(dir) -> watch id | nil, message, code */
static int notify_add(lua_State *L) {
    Notify *n = check_notify(L);
    const char *dir = luaL_checkstring(L, 2);
    wchar_t *wide = luna_widen(dir);
    if (!wide)
        return luna_std_fail_errno(L, "fs.watch", dir, errno);
    DWORD attributes = GetFileAttributesW(wide);
    if (attributes != INVALID_FILE_ATTRIBUTES && !(attributes & FILE_ATTRIBUTE_DIRECTORY)) {
        free(wide);
        return luna_std_fail_errno(L, "fs.watch", dir, ENOTDIR);
    }
    HANDLE handle = CreateFileW(wide, FILE_LIST_DIRECTORY, LUNA_WINFS_SHARE, NULL, OPEN_EXISTING,
                                FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OVERLAPPED, NULL);
    if (handle == INVALID_HANDLE_VALUE) {
        int err = luna_winfs_errno(GetLastError(), wide);
        free(wide);
        return luna_std_fail_errno(L, "fs.watch", dir, err);
    }
    free(wide);
    Watch *w = (Watch *)calloc(1, sizeof *w);
    if (w)
        w->buffer = (DWORD *)malloc(WATCH_BYTES);
    if (n->count == n->capacity && w) {
        int grown = n->capacity ? n->capacity * 2 : 8;
        Watch **bigger = (Watch **)realloc(n->watches, (size_t)grown * sizeof(Watch *));
        if (bigger) {
            n->watches = bigger;
            n->capacity = grown;
        } else {
            free(w->buffer);
            free(w);
            w = NULL;
        }
    }
    if (!w || !w->buffer) {
        CloseHandle(handle);
        return luna_std_fail_errno(L, "fs.watch", dir, ENOMEM);
    }
    w->dir = handle;
    w->id = n->next++;
    if (!watch_arm(n, w)) {
        int err = luna_winfs_errno(GetLastError(), NULL);
        CloseHandle(handle);
        free(w->buffer);
        free(w);
        return luna_std_fail_errno(L, "fs.watch", dir, err);
    }
    n->watches[n->count++] = w;
    lua_pushinteger(L, w->id);
    return 1;
}

/* handle:rm(wd): a watch that is already gone is fine */
static int notify_rm(lua_State *L) {
    Notify *n = check_notify(L);
    int id = (int)luaL_checkinteger(L, 2);
    for (int i = 0; i < n->count; ++i) {
        if (n->watches[i]->id == id) {
            watch_free(n->watches[i]);
            n->watches[i] = n->watches[--n->count];
            break;
        }
    }
    return 0;
}

/* Takes what completed and reads again; 1 if there was any. A directory that was removed or renamed completes with an
 * error and stays unarmed: the rescan finds it gone. */
static int notify_service(Notify *n) {
    int any = 0;
    for (int i = 0; i < n->count; ++i) {
        Watch *w = n->watches[i];
        if (!w->armed || !HasOverlappedIoCompleted(&w->overlapped))
            continue;
        DWORD bytes;
        BOOL ok = GetOverlappedResult(w->dir, &w->overlapped, &bytes, FALSE);
        any = 1;
        w->armed = 0;
        if (ok)
            watch_arm(n, w);
    }
    return any;
}

/* handle:wait(seconds|nil) -> true when events arrived, false on timeout */
static int notify_wait(lua_State *L) {
    Notify *n = check_notify(L);
    DWORD ms = INFINITE;
    if (!lua_isnoneornil(L, 2)) {
        double seconds = luaL_checknumber(L, 2);
        ms = seconds <= 0 ? 0 : seconds > 86400 ? 86400000 : (DWORD)(seconds * 1000 + 0.999);
    }
    ResetEvent(n->event);
    if (notify_service(n)) {
        lua_pushboolean(L, 1);
        return 1;
    }
    if (WaitForSingleObject(n->event, ms) == WAIT_OBJECT_0) {
        ResetEvent(n->event);
        lua_pushboolean(L, notify_service(n));
        return 1;
    }
    lua_pushboolean(L, 0);
    return 1;
}

/* handle:fd() -> the event's handle (for @std.async to wait on) */
static int notify_fd(lua_State *L) {
    lua_pushinteger(L, (lua_Integer)(intptr_t)check_notify(L)->event);
    return 1;
}

static int notify_close(lua_State *L) {
    Notify *n = (Notify *)luaL_checkudata(L, 1, NOTIFY_TYPE);
    if (n->event) {
        for (int i = 0; i < n->count; ++i)
            watch_free(n->watches[i]);
        free(n->watches);
        n->watches = NULL;
        n->count = n->capacity = 0;
        CloseHandle(n->event);
        n->event = NULL;
    }
    return 0;
}

void luna_fs_notify_register(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"add", notify_add}, {"close", notify_close}, {"fd", notify_fd},
        {"rm", notify_rm},   {"wait", notify_wait},   {NULL, NULL},
    };
    luaL_newmetatable(L, NOTIFY_TYPE);
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, notify_close);
    lua_setfield(L, -2, "__gc");
    lua_pop(L, 1);
}

const char *luna_fs_notify_backend(void) {
    return "notify"; /* ReadDirectoryChangesW */
}
