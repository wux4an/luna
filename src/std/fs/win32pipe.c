/*
 *  ________________________________________
 * / luna/src/std/fs/win32pipe.c            \
 * |                                        |
 * | @std.fs's FIFOs on Windows: named      |
 * | pipes, for the bridge (internals/      |
 * | specs/luna-bridge.md)                  |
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

/* Windows has no FIFO files. A FIFO path `<dir>/<name>` is the pipe
 * \\.\pipe\luna-bridge-<hash of dir>-<name>, where the hash is the bridge's two 32-bit polynomial hashes
 * (src/std/bridge/internal/host.lua, and the same in the SDK, src/cmd/bridge/sdk/init.lua) of the bytes of
 * the directory part of the path (up to its last / or \). The SDK opens that name with io.open(name, "r+b").
 *
 * `fs.mkfifo` creates the server end (one instance, byte mode, 64 KiB buffers, nonblocking) and keeps it in a
 * registry by name. `fs.fifo` returns an object over the same server while one is registered (each object
 * holds a reference: the last one to close releases the pipe), else over a client connection to a pipe another
 * process made. A server is connected lazily: a read or a write connects it when a client is waiting
 * (ConnectNamedPipe answers at once, PIPE_NOWAIT), and a client that left is disconnected once its data is read,
 * so the next one can connect. The objects behave as the POSIX ones: a read with nothing to read gives "",
 * and the descriptor is the pipe's HANDLE as an integer, which @std.async's Windows poller watches (it peeks at a
 * pipe). A server with no client cannot be waited for, so the calls that find it unconnected pause a few
 * milliseconds and answer "" (or 0 bytes): a loop around them does not spin. */

#ifdef _WIN32

#include "std/errors.h"

#include "lauxlib.h"

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
#include <windows.h>
#include <sddl.h>

#include "std/winfs.h" /* luna_widen, luna_winfs_errno: the path as a file system sees it */

#define PIPE_PREFIX "\\\\.\\pipe\\luna-bridge-"
#define PIPE_BUFFER 65536
#define PIPE_WAIT_MS 5
#define PIPE_WAIT_MAX_MS 40
#define PIPE_MAX_CHUNK (1u << 20)
#define FIFO_TYPE "std.fs.fifo"

/* A server end: the pipe in the registry. `refs` counts the objects open on it (an entry that no object
 * holds yet waits for fs.fifo). */
typedef struct Pipe {
    struct Pipe *next;
    wchar_t *name;
    HANDLE server;
    int refs;
    int pinned;  /* the registry's own reference, as a FIFO file stays until it is removed: `fs.remove` lets go of it */
    int connected;
    int left;    /* a client was connected and is gone: its end broke (the bridge's liveness of a client) */
    DWORD idle;  /* the pause of the next call that finds no client: it grows while none comes */
} Pipe;

typedef struct {
    HANDLE handle; /* NULL once closed */
    Pipe *pipe;    /* the registry's server, or NULL for a client connection whose handle is ours */
    char *path;
} Fifo;

static Pipe *pipes = NULL;
static CRITICAL_SECTION pipes_lock;
static INIT_ONCE pipes_once = INIT_ONCE_STATIC_INIT;

static BOOL CALLBACK init_pipes_lock(PINIT_ONCE once, PVOID param, PVOID *context) {
    (void)once;
    (void)param;
    (void)context;
    InitializeCriticalSection(&pipes_lock);
    return TRUE;
}

static void lock_pipes(void) {
    InitOnceExecuteOnce(&pipes_once, init_pipes_lock, NULL, NULL);
    EnterCriticalSection(&pipes_lock);
}

static void unlock_pipes(void) {
    LeaveCriticalSection(&pipes_lock);
}

/* The bridge's hash (host.lua's host.hash), in 16 hex digits: unsigned 32-bit arithmetic is the Lua's
 * arithmetic modulo 2^32. */
static void hash_text(const char *text, size_t size, char out[17]) {
    uint32_t a = 5381, b = 52711;
    for (size_t i = 0; i < size; ++i) {
        uint32_t c = (unsigned char)text[i];
        a = a * 33u + c;
        b = b * 31u + c + 7u;
    }
    snprintf(out, 17, "%08x%08x", (unsigned int)a, (unsigned int)b);
}

/* The pipe name of a path (a new wide string, free it), or NULL when it does not fit. */
static wchar_t *pipe_name(const char *path) {
    const char *slash = NULL;
    for (const char *p = path; *p; ++p) {
        if (*p == '/' || *p == '\\')
            slash = p;
    }
    size_t dir_size = slash ? (size_t)(slash - path) : 0;
    const char *name = slash ? slash + 1 : path;
    char hash[17];
    hash_text(path, dir_size, hash);
    char narrow[512];
    int written = snprintf(narrow, sizeof narrow, PIPE_PREFIX "%s-%s", hash, name);
    if (written < 0 || (size_t)written >= sizeof narrow)
        return NULL;
    int needed = MultiByteToWideChar(CP_UTF8, 0, narrow, -1, NULL, 0);
    if (needed <= 0 || needed > 256)
        return NULL;
    wchar_t *wide = (wchar_t *)malloc(sizeof(wchar_t) * (size_t)needed);
    if (!wide)
        return NULL;
    MultiByteToWideChar(CP_UTF8, 0, narrow, -1, wide, needed);
    return wide;
}

/* Windows' error, as the errno of the same meaning (the module's codes and messages follow). */
static int win_fail(lua_State *L, const char *func, const char *subject, DWORD error) {
    int err;
    switch (error) {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
        err = ENOENT;
        break;
    case ERROR_ACCESS_DENIED:
        err = EACCES;
        break;
    case ERROR_ALREADY_EXISTS:
        err = EEXIST;
        break;
    case ERROR_PIPE_BUSY:
        err = EBUSY;
        break;
    case ERROR_BROKEN_PIPE:
    case ERROR_NO_DATA:
    case ERROR_PIPE_NOT_CONNECTED:
        err = EPIPE;
        break;
    case ERROR_INVALID_NAME:
        err = EINVAL;
        break;
    case ERROR_NOT_ENOUGH_MEMORY:
    case ERROR_OUTOFMEMORY:
        err = ENOMEM;
        break;
    default:
        err = EIO;
    }
    return luna_std_fail_errno(L, func, subject, err);
}

/* The registry, under the lock. */
static Pipe *find_pipe(const wchar_t *name) {
    for (Pipe *p = pipes; p; p = p->next) {
        if (wcscmp(p->name, name) == 0)
            return p;
    }
    return NULL;
}

static void drop_pipe(Pipe *victim) {
    for (Pipe **at = &pipes; *at; at = &(*at)->next) {
        if (*at == victim) {
            *at = victim->next;
            break;
        }
    }
    CloseHandle(victim->server);
    free(victim->name);
    free(victim);
}

static void release_pipe(Pipe *p) {
    lock_pipes();
    if (--p->refs <= 0 && !p->pinned)
        drop_pipe(p);
    unlock_pipes();
}

/* Connects the server when a client waits: 1 when one is connected, 0 when none is yet. */
static int pipe_connect(Pipe *p) {
    if (p->connected)
        return 1;
    if (ConnectNamedPipe(p->server, NULL) || GetLastError() == ERROR_PIPE_CONNECTED) {
        p->connected = 1;
        p->idle = 0;
        return 1;
    }
    /* a client that wrote and closed before the server looked (the bridge's hello): its data is still in the pipe, to be
     * read; the first read that finds the pipe empty and broken says the client left */
    if (GetLastError() == ERROR_NO_DATA) {
        p->connected = 1;
        p->idle = 0;
        return 1;
    }
    return 0;
}

/* The client left: the instance waits for the next one (its unread data is gone with it). */
static void pipe_left(Pipe *p) {
    DisconnectNamedPipe(p->server);
    p->connected = 0;
    p->left = 1;
}

/* The pause of a call that found nobody connected: 5 ms at first, doubling while nobody comes, up to 40 ms, so an idle
 * server costs a few wakeups a second (a client is then noticed 40 ms late at most). A connection resets it. */
static void pipe_pause(Pipe *p) {
    DWORD ms = p->idle ? p->idle : PIPE_WAIT_MS;
    Sleep(ms);
    p->idle = ms * 2 > PIPE_WAIT_MAX_MS ? PIPE_WAIT_MAX_MS : ms * 2;
}

static Fifo *check_fifo(lua_State *L) {
    Fifo *fifo = (Fifo *)luaL_checkudata(L, 1, FIFO_TYPE);
    if (!fifo->handle)
        luaL_error(L, "attempt to use a closed fifo (%s)", fifo->path);
    return fifo;
}

static void fifo_release(Fifo *fifo) {
    if (!fifo->handle)
        return;
    if (fifo->pipe)
        release_pipe(fifo->pipe);
    else
        CloseHandle(fifo->handle);
    fifo->handle = NULL;
    fifo->pipe = NULL;
}

/* A security descriptor that gives the pipe to the user running luna alone (the bridge's pipes carry the host's
 * requests, and the default descriptor lets any member of Everyone read them). 1 and the descriptor (free it with
 * LocalFree), or 0. */
static int user_only(PSECURITY_DESCRIPTOR *out) {
    HANDLE token;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token))
        return 0;
    DWORD size = 0;
    GetTokenInformation(token, TokenUser, NULL, 0, &size);
    TOKEN_USER *user = size ? (TOKEN_USER *)malloc(size) : NULL;
    int ok = 0;
    if (user && GetTokenInformation(token, TokenUser, user, size, &size)) {
        LPWSTR sid = NULL;
        if (ConvertSidToStringSidW(user->User.Sid, &sid)) {
            wchar_t sddl[256];
            /* protected DACL, one entry: all access for this user */
            if (swprintf(sddl, 256, L"D:P(A;;GA;;;%ls)", sid) > 0)
                ok = ConvertStringSecurityDescriptorToSecurityDescriptorW(sddl, SDDL_REVISION_1, out, NULL) != 0;
            LocalFree(sid);
        }
    }
    free(user);
    CloseHandle(token);
    return ok;
}

/* mkfifo(path, mode, func) -> true | nil, message, code (the mode has no meaning here) */
static int win_mkfifo(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 3);
    wchar_t *name = pipe_name(path);
    if (!name)
        return luna_std_fail(L, func, "name_too_long", "%s: the pipe name is too long", path);
    /* (the pipe lives in a namespace of its own, but the path is a name like any other: one that is taken, or whose
     * directory is missing, fails as POSIX's mkfifo does) */
    wchar_t *wide = luna_widen(path);
    if (wide) {
        int err = 0;
        if (GetFileAttributesW(wide) != INVALID_FILE_ATTRIBUTES) {
            err = EEXIST;
        } else {
            wchar_t *cut = wcsrchr(wide, L'\\');
            if (cut && cut != wide) {
                *cut = L'\0';
                DWORD parent = GetFileAttributesW(wide);
                if (parent == INVALID_FILE_ATTRIBUTES)
                    err = luna_winfs_errno(GetLastError(), wide);
                else if (!(parent & FILE_ATTRIBUTE_DIRECTORY))
                    err = ENOTDIR;
            }
        }
        free(wide);
        if (err) {
            free(name);
            return luna_std_fail_errno(L, func, path, err);
        }
    }
    lock_pipes();
    if (find_pipe(name)) {
        unlock_pipes();
        free(name);
        return luna_std_fail(L, func, "exists", "%s: exists", path);
    }
    PSECURITY_DESCRIPTOR descriptor = NULL;
    if (!user_only(&descriptor)) {
        unlock_pipes();
        free(name);
        return luna_std_fail(L, func, "permission", "%s: cannot restrict the pipe to the current user", path);
    }
    SECURITY_ATTRIBUTES attributes = { sizeof attributes, descriptor, FALSE };
    HANDLE server = CreateNamedPipeW(name, PIPE_ACCESS_DUPLEX | FILE_FLAG_FIRST_PIPE_INSTANCE,
        PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_NOWAIT | PIPE_REJECT_REMOTE_CLIENTS, 1, PIPE_BUFFER,
        PIPE_BUFFER, 0, &attributes);
    LocalFree(descriptor);
    if (server == INVALID_HANDLE_VALUE) {
        DWORD error = GetLastError();
        /* (FIRST_PIPE_INSTANCE refuses a name that another instance holds with access denied) */
        unlock_pipes();
        free(name);
        return win_fail(L, func, path, error == ERROR_ACCESS_DENIED ? ERROR_ALREADY_EXISTS : error);
    }
    /* The path holds an empty file with the system attribute: it is what makes the pipe exist for stat, list and
     * remove, in this process and in any other (a stat reads such a file as a FIFO). */
    wchar_t *marker_path = luna_widen(path);
    HANDLE marker = marker_path ? CreateFileW(marker_path, GENERIC_WRITE, LUNA_WINFS_SHARE, NULL, CREATE_NEW,
                                              FILE_ATTRIBUTE_SYSTEM, NULL)
                                : INVALID_HANDLE_VALUE;
    if (marker == INVALID_HANDLE_VALUE) {
        int err = marker_path ? luna_winfs_errno(GetLastError(), marker_path) : EINVAL;
        free(marker_path);
        CloseHandle(server);
        unlock_pipes();
        free(name);
        return luna_std_fail_errno(L, func, path, err);
    }
    CloseHandle(marker);
    free(marker_path);
    Pipe *p = (Pipe *)calloc(1, sizeof(Pipe));
    if (!p) {
        CloseHandle(server);
        unlock_pipes();
        free(name);
        return luaL_error(L, "out of memory");
    }
    p->name = name;
    p->server = server;
    p->pinned = 1;
    p->next = pipes;
    pipes = p;
    unlock_pipes();
    lua_pushboolean(L, 1);
    return 1;
}

/* fifo_open(path, func) -> fifo | nil, message, code */
static int win_fifo_open(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    const char *func = luaL_checkstring(L, 2);
    wchar_t *name = pipe_name(path);
    if (!name)
        return luna_std_fail(L, func, "name_too_long", "%s: the pipe name is too long", path);
    HANDLE client = NULL;
    lock_pipes();
    Pipe *p = find_pipe(name);
    if (p)
        p->refs++;
    unlock_pipes();
    if (!p) {
        wchar_t *wide = luna_widen(path);
        DWORD attributes = wide ? GetFileAttributesW(wide) : INVALID_FILE_ATTRIBUTES;
        free(wide);
        /* (a file or a directory is there, and no pipe: only the marker mkfifo makes stands for one) */
        if (attributes != INVALID_FILE_ATTRIBUTES &&
            ((attributes & FILE_ATTRIBUTE_DIRECTORY) || !(attributes & FILE_ATTRIBUTE_SYSTEM))) {
            free(name);
            return luna_std_fail(L, func, "invalid", "%s: not a named pipe", path);
        }
        client = CreateFileW(name, GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_EXISTING, 0, NULL);
        if (client == INVALID_HANDLE_VALUE) {
            DWORD error = GetLastError();
            free(name);
            return win_fail(L, func, path, error);
        }
    }
    free(name);
    Fifo *fifo = (Fifo *)lua_newuserdata(L, sizeof(Fifo));
    fifo->handle = p ? p->server : client;
    fifo->pipe = p;
    fifo->path = NULL;
    luaL_getmetatable(L, FIFO_TYPE);
    lua_setmetatable(L, -2);
    fifo->path = strdup(path);
    if (!fifo->path)
        return luaL_error(L, "out of memory");
    return 1;
}

/* fifo:read(n) -> up to n bytes, "" when nothing is there now | nil, message, code */
static int fifo_read(lua_State *L) {
    Fifo *fifo = check_fifo(L);
    lua_Integer n = luaL_checkinteger(L, 2);
    luaL_argcheck(L, n > 0, 2, "must be greater than 0");
    if (n > (lua_Integer)PIPE_MAX_CHUNK)
        n = (lua_Integer)PIPE_MAX_CHUNK;
    Pipe *p = fifo->pipe;
    if (p && !pipe_connect(p)) {
        pipe_pause(p);
        lua_pushliteral(L, "");
        return 1;
    }
    DWORD available = 0;
    if (!PeekNamedPipe(fifo->handle, NULL, 0, NULL, &available, NULL)) {
        DWORD error = GetLastError();
        /* a server whose client left: its data is read (the peek fails once it is empty), then it waits */
        if (p) {
            pipe_left(p);
            Sleep(PIPE_WAIT_MS);
            lua_pushliteral(L, "");
            return 1;
        }
        return win_fail(L, "fifo:read", fifo->path, error);
    }
    if (available == 0) {
        lua_pushliteral(L, "");
        return 1;
    }
    DWORD want = available < (DWORD)n ? available : (DWORD)n;
    char *buffer = (char *)malloc(want);
    if (!buffer)
        return luaL_error(L, "out of memory");
    DWORD got = 0;
    if (!ReadFile(fifo->handle, buffer, want, &got, NULL)) {
        DWORD error = GetLastError();
        free(buffer);
        return win_fail(L, "fifo:read", fifo->path, error);
    }
    lua_pushlstring(L, buffer, got);
    free(buffer);
    return 1;
}

/* fifo:write(data) -> bytes written (0 when the pipe is full) | nil, message, code */
static int fifo_write(lua_State *L) {
    Fifo *fifo = check_fifo(L);
    size_t size;
    const char *data = luaL_checklstring(L, 2, &size);
    if (size == 0) {
        lua_pushinteger(L, 0);
        return 1;
    }
    Pipe *p = fifo->pipe;
    if (p && !pipe_connect(p)) {
        pipe_pause(p);
        lua_pushinteger(L, 0);
        return 1;
    }
    DWORD want = size > (size_t)PIPE_MAX_CHUNK ? PIPE_MAX_CHUNK : (DWORD)size;
    DWORD put = 0;
    if (!WriteFile(fifo->handle, data, want, &put, NULL)) {
        DWORD error = GetLastError();
        /* a full pipe in nonblocking mode */
        if (error == ERROR_NO_DATA) {
            Sleep(PIPE_WAIT_MS);
            lua_pushinteger(L, 0);
            return 1;
        }
        if (p && (error == ERROR_BROKEN_PIPE || error == ERROR_PIPE_NOT_CONNECTED || error == ERROR_PIPE_LISTENING)) {
            pipe_left(p);
            Sleep(PIPE_WAIT_MS);
            lua_pushinteger(L, 0);
            return 1;
        }
        return win_fail(L, "fifo:write", fifo->path, error);
    }
    if (put == 0)
        Sleep(PIPE_WAIT_MS);
    lua_pushinteger(L, (lua_Integer)put);
    return 1;
}

/* fifo:gone() -> true when a client was connected to this server end and its end has broken: it died or closed
 * (a bridge client that cannot name its process: plain Lua on Windows has no pid). The peek fails only once the
 * data it left is read, so nothing it wrote is lost by learning this. Always false on a client connection. */
static int fifo_gone(lua_State *L) {
    Fifo *fifo = check_fifo(L);
    Pipe *p = fifo->pipe;
    if (p && p->connected && !p->left) {
        DWORD available = 0;
        if (!PeekNamedPipe(fifo->handle, NULL, 0, NULL, &available, NULL))
            p->left = 1;
    }
    lua_pushboolean(L, p && p->left);
    return 1;
}

static int fifo_fd(lua_State *L) {
    lua_pushinteger(L, (lua_Integer)(intptr_t)check_fifo(L)->handle);
    return 1;
}

static int fifo_close(lua_State *L) {
    Fifo *fifo = (Fifo *)luaL_checkudata(L, 1, FIFO_TYPE);
    fifo_release(fifo);
    lua_pushboolean(L, 1);
    return 1;
}

static int fifo_gc(lua_State *L) {
    Fifo *fifo = (Fifo *)luaL_checkudata(L, 1, FIFO_TYPE);
    fifo_release(fifo);
    free(fifo->path);
    fifo->path = NULL;
    return 0;
}

/* fs.remove of a FIFO's path: the registry lets go of the pipe, which goes when no object holds it. A pipe is not a
 * file there, so without this reference one that is opened and closed (the host's check of a client, before the
 * client's box has opened it) would be gone for good. 1 when the path was a registered pipe. */
int luna_fs_win32_unpin(const char *path) {
    wchar_t *name = pipe_name(path);
    if (!name)
        return 0;
    int found = 0;
    lock_pipes();
    Pipe *p = find_pipe(name);
    if (p) {
        found = 1;
        p->pinned = 0;
        if (p->refs <= 0)
            drop_pipe(p);
    }
    unlock_pipes();
    free(name);
    return found;
}

/* Called by native.c on Windows, with the module's table on top of the stack: registers the FIFO type and the
 * module's mkfifo and fifo_open (the POSIX ones are not built there). */
void luna_fs_win32_fifo_register(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"close", fifo_close}, {"fd", fifo_fd}, {"gone", fifo_gone}, {"read", fifo_read}, {"write", fifo_write}, {NULL, NULL},
    };
    luaL_newmetatable(L, FIFO_TYPE);
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, fifo_gc);
    lua_setfield(L, -2, "__gc");
    lua_pop(L, 1);
    lua_pushcfunction(L, win_mkfifo);
    lua_setfield(L, -2, "mkfifo");
    lua_pushcfunction(L, win_fifo_open);
    lua_setfield(L, -2, "fifo_open");
}

#else

/* Not built on other systems (the file is compiled in every directory of @std.fs): nothing to define. */
typedef int luna_fs_win32pipe_unused;

#endif
