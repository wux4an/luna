/*
 *  _________________________________________
 * / luna/process/spawn_windows.c            \
 * |                                         |
 * | @std.process on Windows: CreateProcess, |
 * | pipes, job objects                      |
 * |                                         |
 * | License: MPL 2.0                        |
 * |                                         |
 * \ Copyright (c) 2026 wux4an               /
 *  -----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */



#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <windows.h>

/* The native core of @std.process on Windows (internals/specs/release-pipeline.md, phase 5b, stage 2): the same Lua
 * API as native.c over CreateProcess. What differs, and is documented in std-process.md:
 *   - there are no signals: `kill` ends the program (and its job, when `group` gave it one) whatever the name; the
 *     result says `signal = "KILL"` (or the name asked) for a program this core ended, and a program the console's
 *     Ctrl-C ended reports "INT";
 *   - `group` is a job object (the program and what it starts end together), `detach` leaves the job and the
 *     console; `foreground` has no meaning and is ignored; passing descriptors (`files`) is refused;
 *   - pipes are anonymous (a megabyte of buffer): a wait looks at them with PeekNamedPipe on a short tick, and a
 *     write blocks while the pipe is full. `run`'s input is written by a thread, so a program that answers while
 *     it is still being fed cannot deadlock. */

static double monotonic(void) {
    LARGE_INTEGER frequency, now;
    QueryPerformanceFrequency(&frequency);
    QueryPerformanceCounter(&now);
    return (double)now.QuadPart / (double)frequency.QuadPart;
}

/* The errno that stands for a Windows error. */
static int errno_of(DWORD error) {
    switch (error) {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
    case ERROR_INVALID_NAME:
        return ENOENT;
    case ERROR_ACCESS_DENIED:
    case ERROR_SHARING_VIOLATION:
        return EACCES;
    case ERROR_BAD_EXE_FORMAT:
    case ERROR_BAD_FORMAT:
        return ENOEXEC;
    case ERROR_NOT_ENOUGH_MEMORY:
    case ERROR_OUTOFMEMORY:
        return ENOMEM;
    case ERROR_FILENAME_EXCED_RANGE:
        return ENAMETOOLONG;
    case ERROR_DIRECTORY:
        return ENOTDIR;
    default:
        return EIO;
    }
}

/* --- UTF-8 and UTF-16 -------------------------------------------------------------------- */

static wchar_t *widen(const char *text) {
    int n = MultiByteToWideChar(CP_UTF8, 0, text, -1, NULL, 0);
    if (n <= 0)
        return NULL;
    wchar_t *wide = malloc(sizeof(wchar_t) * (size_t)n);
    if (wide && MultiByteToWideChar(CP_UTF8, 0, text, -1, wide, n) <= 0) {
        free(wide);
        return NULL;
    }
    return wide;
}

/* --- Signal names ------------------------------------------------------------------------- */

static const struct {
    int number;
    const char *name;
} SIGNALS[] = {
    {1, "HUP"}, {2, "INT"}, {3, "QUIT"}, {6, "ABRT"}, {9, "KILL"}, {15, "TERM"},
};

static void push_signal_name(lua_State *L, int number) {
    for (size_t i = 0; i < sizeof(SIGNALS) / sizeof(SIGNALS[0]); ++i) {
        if (SIGNALS[i].number == number) {
            lua_pushstring(L, SIGNALS[i].name);
            return;
        }
    }
    lua_pushfstring(L, "SIG%d", number);
}

static int check_signal(lua_State *L, int index) {
    if (lua_type(L, index) == LUA_TNUMBER) {
        int number = (int)lua_tointeger(L, index);
        luaL_argcheck(L, number >= 0 && number < 65, index, "unknown signal");
        return number;
    }
    const char *name = luaL_checkstring(L, index);
    if (strncmp(name, "SIG", 3) == 0)
        name += 3;
    for (size_t i = 0; i < sizeof(SIGNALS) / sizeof(SIGNALS[0]); ++i) {
        if (strcmp(SIGNALS[i].name, name) == 0)
            return SIGNALS[i].number;
    }
    return luaL_argerror(L, index, lua_pushfstring(L, "unknown signal \"%s\"", lua_tostring(L, index)));
}

/* --- Children ----------------------------------------------------------------------------- */

#define CHILD_TYPE "std.process.child"

typedef struct {
    char *data;
    size_t size, capacity;
} Buffer;

typedef struct {
    double deadline; /* 0: none */
    double grace;
    int kill;
    double kill_at;
    int term_sent, kill_sent;
} Deadline;

typedef struct {
    DWORD pid;
    HANDLE process;     /* NULL once closed */
    HANDLE job;         /* the program's job when `group` */
    HANDLE in, out, err; /* our ends of the pipes; NULL: none or closed */
    HANDLE writer;      /* the thread that feeds `run`'s input */
    int capture_out, capture_err;
    int stdin_pipe, stdout_pipe;
    int detached;
    int reaped;
    DWORD exit_code;
    int signaled;       /* this core ended it, with this signal */
    int timed_out;
    double cpu;         /* user + kernel CPU seconds, once reaped */
    double started;
    Buffer stdout_buffer, stderr_buffer;
    Buffer pending;
    size_t pending_at;
    Deadline step;
    size_t written;
    double read_deadline;
    int writer_started;
} Child;

typedef struct {
    int fds[4];
    char modes[4];
    int n;
    int ms;
} Want;

#define WOULD_BLOCK (-1)
#define TICK_MS 2

static int as_fd(HANDLE h) {
    return (int)(intptr_t)h;
}

static int push_want(lua_State *L, const Want *want) {
    lua_pushboolean(L, 0);
    lua_createtable(L, want->n * 2, 0);
    for (int i = 0; i < want->n; ++i) {
        lua_pushinteger(L, want->fds[i]);
        lua_rawseti(L, -2, 2 * i + 1);
        lua_pushlstring(L, &want->modes[i], 1);
        lua_rawseti(L, -2, 2 * i + 2);
    }
    if (want->ms < 0)
        lua_pushnil(L);
    else
        lua_pushnumber(L, want->ms / 1000.0);
    return 3;
}

static int buffer_add(Buffer *b, const char *data, size_t size) {
    if (b->size + size > b->capacity) {
        size_t capacity = b->capacity ? b->capacity : 8192;
        while (capacity < b->size + size)
            capacity *= 2;
        char *grown = realloc(b->data, capacity);
        if (!grown)
            return ENOMEM;
        b->data = grown;
        b->capacity = capacity;
    }
    memcpy(b->data + b->size, data, size);
    b->size += size;
    return 0;
}

static void close_handle(HANDLE *h) {
    if (*h) {
        CloseHandle(*h);
        *h = NULL;
    }
}

/* The result of looking at a pipe's read end: 1 data (or the end: the read says which), 0 nothing yet. */
static int pipe_ready(HANDLE h) {
    DWORD available = 0;
    if (!PeekNamedPipe(h, NULL, 0, NULL, &available, NULL))
        return 1; /* broken: the read reports the end */
    return available > 0;
}

/* Reads what is there (at most `size`): bytes, 0 at the end. */
static int pipe_read(HANDLE h, char *buffer, DWORD size) {
    DWORD got = 0;
    if (!ReadFile(h, buffer, size, &got, NULL))
        return 0;
    return (int)got;
}

static void end_child(Child *child, int sig) {
    if (child->reaped)
        return;
    child->signaled = sig;
    if (child->job)
        TerminateJobObject(child->job, 128 + (UINT)sig);
    else if (child->process)
        TerminateProcess(child->process, 128 + (UINT)sig);
}

static int try_reap(Child *child, DWORD wait_ms) {
    if (child->reaped)
        return 1;
    if (WaitForSingleObject(child->process, wait_ms) != WAIT_OBJECT_0)
        return 0;
    DWORD code = 0;
    GetExitCodeProcess(child->process, &code);
    child->exit_code = code;
    FILETIME created, exited, kernel, user;
    if (GetProcessTimes(child->process, &created, &exited, &kernel, &user)) {
        ULARGE_INTEGER k, u;
        k.LowPart = kernel.dwLowDateTime, k.HighPart = kernel.dwHighDateTime;
        u.LowPart = user.dwLowDateTime, u.HighPart = user.dwHighDateTime;
        child->cpu = (double)(k.QuadPart + u.QuadPart) / 1e7; /* 100 ns ticks */
    }
    child->reaped = 1;
    close_handle(&child->process);
    return 1;
}

static int check_deadline(Child *child, Deadline *d) {
    if (!d->deadline)
        return 0;
    double now = monotonic();
    if (now < d->deadline)
        return 0;
    if (!d->kill)
        return 1;
    if (!d->term_sent) {
        end_child(child, 15);
        d->term_sent = 1;
        d->kill_at = now + d->grace;
        child->timed_out = 1;
    } else if (!d->kill_sent && now >= d->kill_at) {
        end_child(child, 9);
        d->kill_sent = 1;
    }
    return 0;
}

static int next_wait(const Deadline *d, int cap_ms) {
    if (!d->deadline || (d->kill && d->kill_sent))
        return cap_ms;
    double when = d->term_sent ? d->kill_at : d->deadline;
    double ms = (when - monotonic()) * 1000 + 1;
    if (ms < 0)
        ms = 0;
    if (cap_ms >= 0 && ms > cap_ms)
        ms = cap_ms;
    return ms > INT_MAX ? INT_MAX : (int)ms;
}

/* --- The thread that feeds input -------------------------------------------------------- */

typedef struct {
    HANDLE pipe;
    char *data;
    size_t size;
} Feed;

static DWORD WINAPI feed_main(LPVOID argument) {
    Feed *feed = (Feed *)argument;
    size_t done = 0;
    while (done < feed->size) {
        DWORD chunk = feed->size - done > 65536 ? 65536 : (DWORD)(feed->size - done), wrote = 0;
        if (!WriteFile(feed->pipe, feed->data + done, chunk, &wrote, NULL) || wrote == 0)
            break; /* the program closed its input */
        done += wrote;
    }
    CloseHandle(feed->pipe);
    free(feed->data);
    free(feed);
    return 0;
}

static int start_feed(Child *child, const char *input, size_t size) {
    Feed *feed = malloc(sizeof *feed);
    if (!feed)
        return ENOMEM;
    feed->data = malloc(size ? size : 1);
    if (!feed->data) {
        free(feed);
        return ENOMEM;
    }
    memcpy(feed->data, input, size);
    feed->size = size;
    feed->pipe = child->in;
    child->in = NULL;
    HANDLE thread = CreateThread(NULL, 0, feed_main, feed, 0, NULL);
    if (!thread) {
        child->in = feed->pipe;
        free(feed->data);
        free(feed);
        return EAGAIN;
    }
    child->writer = thread; /* (kept to be closed; the thread ends by itself) */
    child->writer_started = 1;
    return 0;
}

/* --- Waiting -------------------------------------------------------------------------------- */

/* Feeds `input` (a thread does it), drains the captured outputs until they end, then waits for the child, honoring
 * the deadline. Returns 0, 1 when a non-killing deadline passed first, or an errno. With `want`, it never blocks:
 * WOULD_BLOCK and what it would wait for. */
static int drain(Child *child, const char *input, size_t input_size, Deadline *d, Want *want) {
    char chunk[65536];
    if (input && !child->writer_started && child->in) {
        int err = start_feed(child, input, input_size);
        if (err)
            return err;
    }
    for (;;) {
        int progressed = 0, open = 0;
        HANDLE *ends[2] = {&child->out, &child->err};
        int capture[2] = {child->capture_out, child->capture_err};
        Buffer *buffers[2] = {&child->stdout_buffer, &child->stderr_buffer};
        Want next = {{0}, {0}, 0, -1};
        for (int k = 0; k < 2; ++k) {
            if (!*ends[k] || !capture[k])
                continue;
            ++open;
            if (pipe_ready(*ends[k])) {
                int r = pipe_read(*ends[k], chunk, sizeof chunk);
                if (r > 0) {
                    if (buffer_add(buffers[k], chunk, (size_t)r) != 0)
                        return ENOMEM;
                } else {
                    close_handle(ends[k]);
                }
                progressed = 1;
            } else if (next.n < 4) {
                next.fds[next.n] = as_fd(*ends[k]);
                next.modes[next.n++] = 'r';
            }
        }
        if (check_deadline(child, d))
            return 1;
        if (progressed)
            continue;
        if (open == 0)
            break;
        if (want) {
            next.ms = next_wait(d, -1);
            *want = next;
            return WOULD_BLOCK;
        }
        /* (the program's end is looked at too: it may end with an output still open in a grandchild) */
        try_reap(child, (DWORD)next_wait(d, TICK_MS));
    }
    /* Every captured output ended: wait for the exit itself. */
    while (!try_reap(child, 0)) {
        if (check_deadline(child, d))
            return 1;
        if (want) {
            want->n = 0;
            want->fds[want->n] = as_fd(child->process);
            want->modes[want->n++] = 'r';
            want->ms = next_wait(d, -1);
            return WOULD_BLOCK;
        }
        DWORD ms = (DWORD)next_wait(d, d->deadline == 0 ? INFINITE : 50);
        if (try_reap(child, ms))
            break;
    }
    return 0;
}

static void push_buffer(lua_State *L, Buffer *b) {
    lua_pushlstring(L, b->data ? b->data : "", b->size);
}

static void push_result(lua_State *L, Child *child) {
    lua_createtable(L, 0, 8);
    int sig = child->signaled;
    if (!sig && child->exit_code == 0xC000013Au) /* STATUS_CONTROL_C_EXIT */
        sig = 2;
    lua_pushboolean(L, !sig && child->exit_code == 0);
    lua_setfield(L, -2, "ok");
    if (sig) {
        push_signal_name(L, sig);
        lua_setfield(L, -2, "signal");
        lua_pushinteger(L, sig);
        lua_setfield(L, -2, "signal_number");
    } else {
        lua_pushinteger(L, (lua_Integer)child->exit_code);
        lua_setfield(L, -2, "code");
    }
    lua_pushboolean(L, child->timed_out);
    lua_setfield(L, -2, "timed_out");
    push_buffer(L, &child->stdout_buffer);
    lua_setfield(L, -2, "stdout");
    push_buffer(L, &child->stderr_buffer);
    lua_setfield(L, -2, "stderr");
    lua_pushnumber(L, monotonic() - child->started);
    lua_setfield(L, -2, "duration");
    lua_pushnumber(L, child->cpu);
    lua_setfield(L, -2, "cpu");
    lua_pushinteger(L, (lua_Integer)child->pid);
    lua_setfield(L, -2, "pid");
}

static Child *check_child(lua_State *L) {
    return (Child *)luaL_checkudata(L, 1, CHILD_TYPE);
}

enum { STEP_NONE, STEP_FIRST, STEP_MORE };

static int step_mode(lua_State *L, int index) {
    if (lua_isnoneornil(L, index))
        return STEP_NONE;
    return lua_type(L, index) == LUA_TSTRING ? STEP_MORE : STEP_FIRST;
}

static int child_communicate(lua_State *L) {
    Child *child = check_child(L);
    size_t input_size = 0;
    const char *input = lua_isnil(L, 2) ? NULL : luaL_checklstring(L, 2, &input_size);
    double timeout = luaL_optnumber(L, 3, 0);
    const char *func = luaL_checkstring(L, 5);
    int step = step_mode(L, 6);
    Deadline d = {timeout > 0 ? child->started + timeout : 0, luaL_optnumber(L, 4, 1), 1, 0, 0, 0};
    if (step != STEP_MORE) {
        child->step = d;
        child->written = 0;
    }
    Want want;
    int err = drain(child, input, input_size, &child->step, step ? &want : NULL);
    if (err == WOULD_BLOCK)
        return push_want(L, &want);
    if (err > 1)
        return luna_std_fail_errno(L, func, "wait", err);
    push_result(L, child);
    return 1;
}

static int child_wait(lua_State *L) {
    Child *child = check_child(L);
    double timeout = luaL_optnumber(L, 2, -1);
    const char *func = luaL_optstring(L, 3, "child:wait");
    int step = step_mode(L, 4);
    if (step != STEP_MORE)
        child->step = (Deadline){timeout >= 0 ? monotonic() + (timeout > 0 ? timeout : 1e-9) : 0, 0, 0, 0, 0, 0};
    Want want;
    int err = drain(child, NULL, 0, &child->step, step ? &want : NULL);
    if (err == WOULD_BLOCK)
        return push_want(L, &want);
    if (err == 1)
        return luna_std_fail(L, func, "timeout", "process %d still running after %f s", (int)child->pid, timeout);
    if (err)
        return luna_std_fail_errno(L, func, "wait", err);
    push_result(L, child);
    return 1;
}

static int child_kill(lua_State *L) {
    Child *child = check_child(L);
    int sig = lua_isnoneornil(L, 2) ? 15 : check_signal(L, 2);
    if (child->reaped || try_reap(child, 0))
        return luna_std_fail(L, "child:kill", "not_found", "process %d has ended", (int)child->pid);
    end_child(child, sig ? sig : 15);
    lua_pushboolean(L, 1);
    return 1;
}

static int child_running(lua_State *L) {
    Child *child = check_child(L);
    lua_pushboolean(L, !try_reap(child, 0));
    return 1;
}

static void need_pipe(lua_State *L, int ok, const char *what, const char *method) {
    if (!ok)
        luaL_error(L, "child:%s: %s is not a pipe (open it with %s = \"pipe\")", method, what, what);
}

/* child:write(data, step): blocks until written (the pipe has a megabyte of room). */
static int child_write(lua_State *L) {
    Child *child = check_child(L);
    size_t size;
    const char *data = luaL_checklstring(L, 2, &size);
    need_pipe(L, child->stdin_pipe, "stdin", "write");
    if (!child->in)
        return luna_std_fail(L, "child:write", "invalid", "stdin is closed");
    size_t done = 0;
    while (done < size) {
        DWORD chunk = size - done > 65536 ? 65536 : (DWORD)(size - done), wrote = 0;
        if (!WriteFile(child->in, data + done, chunk, &wrote, NULL))
            return luna_std_fail_errno(L, "child:write", "stdin", EPIPE);
        done += wrote;
    }
    lua_pushboolean(L, 1);
    return 1;
}

static int child_close_stdin(lua_State *L) {
    Child *child = check_child(L);
    close_handle(&child->in);
    lua_pushboolean(L, 1);
    return 1;
}

/* Reads more of stdout into `pending`. Returns 1, 0 at the end, -1 on error, -2 when the deadline passed, -3 when it
 * would wait (in steps). */
static int fill(Child *child, double deadline, int step) {
    char chunk[65536];
    for (;;) {
        if (!child->out)
            return 0;
        if (pipe_ready(child->out)) {
            int n = pipe_read(child->out, chunk, sizeof chunk);
            if (n > 0) {
                if (child->pending_at > 0 && child->pending_at == child->pending.size)
                    child->pending.size = child->pending_at = 0;
                if (buffer_add(&child->pending, chunk, (size_t)n) != 0) {
                    errno = ENOMEM;
                    return -1;
                }
                return 1;
            }
            close_handle(&child->out);
            return 0;
        }
        if (step)
            return -3;
        if (deadline > 0 && monotonic() >= deadline)
            return -2;
        Sleep(TICK_MS);
    }
}

static size_t available(const Child *child) {
    return child->pending.size - child->pending_at;
}

static int child_read(lua_State *L) {
    Child *child = check_child(L);
    lua_Integer n = luaL_optinteger(L, 2, 0);
    luaL_argcheck(L, n >= 0, 2, "must be 0 or more");
    double timeout = luaL_optnumber(L, 3, -1);
    int step = step_mode(L, 4);
    need_pipe(L, child->stdout_pipe, "stdout", "read");
    if (step != STEP_MORE)
        child->read_deadline = timeout >= 0 ? monotonic() + (timeout > 0 ? timeout : 1e-9) : 0;
    if (available(child) == 0 && child->out) {
        int result = fill(child, child->read_deadline, step);
        if (result == -3) {
            double left = child->read_deadline > 0 ? child->read_deadline - monotonic() : -1;
            Want want = {{as_fd(child->out)}, {'r'}, 1, left < 0 ? -1 : (int)(left * 1000) + 1};
            return push_want(L, &want);
        }
        if (result == -2)
            return luna_std_fail(L, "child:read", "timeout", "nothing arrived on stdout in %f s", timeout);
        if (result < 0)
            return luna_std_fail_errno(L, "child:read", "stdout", errno);
    }
    size_t count = available(child);
    if (count == 0) {
        lua_pushnil(L);
        return 1;
    }
    if (n > 0 && (size_t)n < count)
        count = (size_t)n;
    lua_pushlstring(L, child->pending.data + child->pending_at, count);
    child->pending_at += count;
    return 1;
}

static int next_line(lua_State *L, Child *child, int step) {
    for (;;) {
        const char *start = child->pending.data ? child->pending.data + child->pending_at : NULL;
        const char *newline = start ? memchr(start, '\n', available(child)) : NULL;
        if (newline) {
            lua_pushlstring(L, start, (size_t)(newline - start));
            child->pending_at += (size_t)(newline - start) + 1;
            return 1;
        }
        if (!child->out) {
            if (available(child) == 0)
                return 0;
            lua_pushlstring(L, start, available(child));
            child->pending_at = child->pending.size;
            return 1;
        }
        int result = fill(child, 0, step);
        if (result == -3)
            return -3;
        if (result < 0)
            return -1;
    }
}

static int lines_next(lua_State *L) {
    Child *child = (Child *)lua_touserdata(L, lua_upvalueindex(1));
    int result = next_line(L, child, 0);
    if (result < 0)
        return luaL_error(L, "child:lines: stdout: %s", strerror(errno));
    if (result == 0)
        lua_pushnil(L);
    return 1;
}

static int child_line_step(lua_State *L) {
    Child *child = check_child(L);
    need_pipe(L, child->stdout_pipe, "stdout", "lines");
    int result = next_line(L, child, 1);
    if (result == -3) {
        Want want = {{as_fd(child->out)}, {'r'}, 1, -1};
        return push_want(L, &want);
    }
    if (result < 0)
        return luaL_error(L, "child:lines: stdout: %s", strerror(errno));
    if (result == 0)
        lua_pushnil(L);
    return 1;
}

static int child_lines(lua_State *L) {
    Child *child = check_child(L);
    need_pipe(L, child->stdout_pipe, "stdout", "lines");
    lua_pushvalue(L, 1);
    lua_pushcclosure(L, lines_next, 1);
    return 1;
}

static int child_gc(lua_State *L) {
    Child *child = check_child(L);
    if (!child->reaped && !child->detached && child->process) {
        end_child(child, 9);
        try_reap(child, INFINITE);
    }
    close_handle(&child->in);
    close_handle(&child->out);
    close_handle(&child->err);
    close_handle(&child->process);
    close_handle(&child->job);
    close_handle(&child->writer);
    free(child->stdout_buffer.data);
    free(child->stderr_buffer.data);
    free(child->pending.data);
    memset(&child->stdout_buffer, 0, sizeof(Buffer));
    memset(&child->stderr_buffer, 0, sizeof(Buffer));
    memset(&child->pending, 0, sizeof(Buffer));
    return 0;
}

static int child_index(lua_State *L) {
    Child *child = check_child(L);
    const char *key = lua_tostring(L, 2);
    if (key && strcmp(key, "pid") == 0) {
        lua_pushinteger(L, (lua_Integer)child->pid);
        return 1;
    }
    lua_pushvalue(L, 2);
    lua_rawget(L, lua_upvalueindex(1));
    return 1;
}

/* --- Spawning ------------------------------------------------------------------------------- */

enum { STREAM_INHERIT, STREAM_NULL, STREAM_PIPE, STREAM_CAPTURE, STREAM_STDOUT };

static int stream_mode(lua_State *L, int index) {
    static const char *const names[] = {"inherit", "null", "pipe", "capture", "stdout", NULL};
    return luaL_checkoption(L, index, NULL, names);
}

/* A command line for CreateProcess from an array of strings at `index`, quoted so that CommandLineToArgvW (and the
 * C runtime) give the same arguments back. */
static wchar_t *command_line(lua_State *L, int index) {
    int count = (int)lua_objlen(L, index);
    size_t capacity = 256, used = 0;
    wchar_t *line = malloc(capacity * sizeof(wchar_t));
    if (!line)
        return NULL;
    for (int i = 1; i <= count; ++i) {
        lua_rawgeti(L, index, i);
        wchar_t *arg = widen(lua_tostring(L, -1));
        lua_pop(L, 1);
        if (!arg) {
            free(line);
            return NULL;
        }
        size_t length = wcslen(arg);
        int quote = length == 0 || wcspbrk(arg, L" \t\n\v\"") != NULL;
        if (used + 2 * length + 4 > capacity) {
            while (used + 2 * length + 4 > capacity)
                capacity *= 2;
            wchar_t *grown = realloc(line, capacity * sizeof(wchar_t));
            if (!grown) {
                free(line);
                free(arg);
                return NULL;
            }
            line = grown;
        }
        if (i > 1)
            line[used++] = L' ';
        if (quote)
            line[used++] = L'"';
        for (size_t at = 0; at < length;) {
            size_t slashes = 0;
            while (at < length && arg[at] == L'\\') {
                ++slashes;
                ++at;
            }
            if (at == length) {
                /* (backslashes before the closing quote are doubled) */
                for (size_t k = 0; k < slashes * (quote ? 2 : 1); ++k)
                    line[used++] = L'\\';
            } else if (arg[at] == L'"') {
                for (size_t k = 0; k < slashes * 2 + 1; ++k)
                    line[used++] = L'\\';
                line[used++] = L'"';
                ++at;
            } else {
                for (size_t k = 0; k < slashes; ++k)
                    line[used++] = L'\\';
                line[used++] = arg[at++];
            }
        }
        if (quote)
            line[used++] = L'"';
        free(arg);
    }
    line[used] = 0;
    return line;
}

/* The environment block from an array of "NAME=value" strings. */
static wchar_t *environment_block(lua_State *L, int index) {
    int count = (int)lua_objlen(L, index);
    size_t capacity = 1024, used = 0;
    wchar_t *block = malloc(capacity * sizeof(wchar_t));
    if (!block)
        return NULL;
    for (int i = 1; i <= count; ++i) {
        lua_rawgeti(L, index, i);
        wchar_t *entry = widen(lua_tostring(L, -1));
        lua_pop(L, 1);
        if (!entry) {
            free(block);
            return NULL;
        }
        size_t length = wcslen(entry) + 1;
        if (used + length + 2 > capacity) {
            while (used + length + 2 > capacity)
                capacity *= 2;
            wchar_t *grown = realloc(block, capacity * sizeof(wchar_t));
            if (!grown) {
                free(block);
                free(entry);
                return NULL;
            }
            block = grown;
        }
        memcpy(block + used, entry, length * sizeof(wchar_t));
        used += length;
        free(entry);
    }
    block[used++] = 0;
    if (count == 0)
        block[used++] = 0;
    return block;
}

static int has_extension(const wchar_t *path) {
    const wchar_t *dot = wcsrchr(path, L'.');
    const wchar_t *slash = wcsrchr(path, L'/');
    const wchar_t *back = wcsrchr(path, L'\\');
    if (back && (!slash || back > slash))
        slash = back;
    return dot && (!slash || dot > slash);
}

static int is_file(const wchar_t *path) {
    DWORD attributes = GetFileAttributesW(path);
    return attributes != INVALID_FILE_ATTRIBUTES && !(attributes & FILE_ATTRIBUTE_DIRECTORY);
}

static void inheritable(HANDLE h) {
    SetHandleInformation(h, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);
}

/* A pipe with `ours` for this process only: 0 on success. */
static int make_pipe(HANDLE *read_end, HANDLE *write_end, int ours_is_read) {
    SECURITY_ATTRIBUTES attributes = {sizeof attributes, NULL, TRUE};
    if (!CreatePipe(read_end, write_end, &attributes, 1 << 20))
        return errno_of(GetLastError());
    SetHandleInformation(ours_is_read ? *read_end : *write_end, HANDLE_FLAG_INHERIT, 0);
    return 0;
}

/* spawn(path, argv, envp|nil, cwd|nil, stdin, stdout, stderr, group, detach, func, files|nil, foreground) */
static int core_spawn(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    const char *cwd = luaL_optstring(L, 4, NULL);
    int modes[3] = {stream_mode(L, 5), stream_mode(L, 6), stream_mode(L, 7)};
    int group = lua_toboolean(L, 8);
    int detached = lua_toboolean(L, 9);
    const char *func = luaL_checkstring(L, 10);
    if (lua_istable(L, 11) && lua_objlen(L, 11) > 0)
        return luna_std_fail(L, func, "unsupported", "passing descriptors to a program is not available on Windows");

    wchar_t *application = widen(path);
    wchar_t *cwd_wide = cwd ? widen(cwd) : NULL;
    wchar_t *line = command_line(L, 2);
    wchar_t *environment = lua_isnil(L, 3) ? NULL : environment_block(L, 3);
    if (!application || !line || (cwd && !cwd_wide) || (!lua_isnil(L, 3) && !environment)) {
        free(application);
        free(cwd_wide);
        free(line);
        free(environment);
        return luna_std_fail_errno(L, func, path, ENOMEM);
    }
    /* A program named without its extension: CreateProcess would add .exe to a command line, not to this path. */
    if (!has_extension(application) && !is_file(application)) {
        size_t n = wcslen(application);
        wchar_t *with = malloc((n + 5) * sizeof(wchar_t));
        if (with) {
            memcpy(with, application, n * sizeof(wchar_t));
            memcpy(with + n, L".exe", 5 * sizeof(wchar_t));
            if (is_file(with)) {
                free(application);
                application = with;
            } else {
                free(with);
            }
        }
    }
    if (cwd_wide) {
        DWORD attributes = GetFileAttributesW(cwd_wide);
        if (attributes == INVALID_FILE_ATTRIBUTES || !(attributes & FILE_ATTRIBUTE_DIRECTORY)) {
            int err = attributes == INVALID_FILE_ATTRIBUTES ? ENOENT : ENOTDIR;
            free(application);
            free(cwd_wide);
            free(line);
            free(environment);
            return luna_std_fail_errno(L, func, cwd, err);
        }
    }
    if (!is_file(application)) {
        free(application);
        free(cwd_wide);
        free(line);
        free(environment);
        return luna_std_fail_errno(L, func, path, ENOENT);
    }

    Child *child = (Child *)lua_newuserdata(L, sizeof(Child));
    memset(child, 0, sizeof(*child));
    child->reaped = 1; /* until it exists */
    luaL_getmetatable(L, CHILD_TYPE);
    lua_setmetatable(L, -2);

    HANDLE theirs[3] = {NULL, NULL, NULL}, ours[3] = {NULL, NULL, NULL};
    int owned[3] = {0, 0, 0}; /* theirs[i] is ours to close after the spawn */
    int err = 0;
    for (int i = 0; i < 3 && !err; ++i) {
        if (modes[i] == STREAM_PIPE || modes[i] == STREAM_CAPTURE) {
            HANDLE read_end, write_end;
            err = make_pipe(&read_end, &write_end, i != 0);
            if (!err) {
                theirs[i] = i == 0 ? read_end : write_end;
                ours[i] = i == 0 ? write_end : read_end;
                owned[i] = 1;
            }
        } else if (modes[i] == STREAM_NULL) {
            SECURITY_ATTRIBUTES attributes = {sizeof attributes, NULL, TRUE};
            theirs[i] = CreateFileW(L"NUL", i == 0 ? GENERIC_READ : GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                    &attributes, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
            if (theirs[i] == INVALID_HANDLE_VALUE) {
                theirs[i] = NULL;
                err = errno_of(GetLastError());
            }
            owned[i] = 1;
        }
    }
    for (int i = 0; i < 3 && !err; ++i) {
        if (modes[i] == STREAM_INHERIT) {
            HANDLE h = GetStdHandle(i == 0 ? STD_INPUT_HANDLE : i == 1 ? STD_OUTPUT_HANDLE : STD_ERROR_HANDLE);
            if (h == NULL || h == INVALID_HANDLE_VALUE) {
                SECURITY_ATTRIBUTES attributes = {sizeof attributes, NULL, TRUE};
                h = CreateFileW(L"NUL", i == 0 ? GENERIC_READ : GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                &attributes, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
                owned[i] = 1;
            } else {
                inheritable(h);
            }
            theirs[i] = h;
        }
    }
    if (!err && modes[2] == STREAM_STDOUT)
        theirs[2] = theirs[1];

    PROCESS_INFORMATION info;
    memset(&info, 0, sizeof info);
    HANDLE job = NULL;
    if (!err) {
        /* Only these handles are inherited (not every inheritable handle of this process: a pipe of another
         * spawn would stay open in this child and hold its reader). */
        HANDLE list[3];
        int nlist = 0;
        for (int i = 0; i < 3; ++i) {
            int seen = 0;
            for (int k = 0; k < nlist; ++k)
                seen = seen || list[k] == theirs[i];
            if (theirs[i] && !seen)
                list[nlist++] = theirs[i];
        }
        SIZE_T size = 0;
        InitializeProcThreadAttributeList(NULL, 1, 0, &size);
        LPPROC_THREAD_ATTRIBUTE_LIST attributes = malloc(size);
        STARTUPINFOEXW startup;
        memset(&startup, 0, sizeof startup);
        startup.StartupInfo.cb = sizeof startup;
        startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
        startup.StartupInfo.hStdInput = theirs[0];
        startup.StartupInfo.hStdOutput = theirs[1];
        startup.StartupInfo.hStdError = theirs[2];
        DWORD flags = CREATE_UNICODE_ENVIRONMENT | EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED;
        if (detached)
            flags |= DETACHED_PROCESS | CREATE_NEW_PROCESS_GROUP;
        if (!attributes || !InitializeProcThreadAttributeList(attributes, 1, 0, &size) ||
            !UpdateProcThreadAttribute(attributes, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST, list,
                                       (SIZE_T)nlist * sizeof(HANDLE), NULL, NULL)) {
            err = ENOMEM;
        } else {
            startup.lpAttributeList = attributes;
            if (!CreateProcessW(application, line, NULL, NULL, TRUE, flags, environment, cwd_wide,
                                &startup.StartupInfo, &info))
                err = errno_of(GetLastError());
            DeleteProcThreadAttributeList(attributes);
        }
        free(attributes);
    }
    free(application);
    free(cwd_wide);
    free(line);
    free(environment);
    if (!err) {
        if (group && !detached) {
            job = CreateJobObjectW(NULL, NULL);
            if (job && !AssignProcessToJobObject(job, info.hProcess)) {
                /* (a job that cannot hold it: the program alone is what `kill` ends) */
                CloseHandle(job);
                job = NULL;
            }
        }
        ResumeThread(info.hThread);
        CloseHandle(info.hThread);
        child->pid = info.dwProcessId;
        child->process = info.hProcess;
        child->job = job;
        child->reaped = 0;
        child->started = monotonic();
        child->detached = detached;
    }
    /* Our ends stay; the child's ends close here. */
    for (int i = 0; i < 3; ++i) {
        if (owned[i] && theirs[i] && !(i == 2 && modes[2] == STREAM_STDOUT))
            CloseHandle(theirs[i]);
        if (err && ours[i])
            CloseHandle(ours[i]);
    }
    if (err)
        return luna_std_fail_errno(L, func, path, err);
    child->in = ours[0];
    child->out = ours[1];
    child->err = ours[2];
    child->capture_out = modes[1] == STREAM_CAPTURE;
    child->capture_err = modes[2] == STREAM_CAPTURE;
    child->stdin_pipe = modes[0] == STREAM_PIPE;
    child->stdout_pipe = modes[1] == STREAM_PIPE;
    return 1;
}

/* which(name, PATH) -> path | nil: the directories of PATH (`;`), the name as it is and with .exe, .com, .bat, .cmd. */
static int core_which(lua_State *L) {
    const char *name = luaL_checkstring(L, 1);
    const char *search = luaL_checkstring(L, 2);
    wchar_t *wide_name = widen(name);
    wchar_t *wide_search = widen(search);
    int found = 0;
    if (wide_name && wide_search && wide_name[0]) {
        static const wchar_t *const extensions[] = {L"", L".exe", L".com", L".bat", L".cmd"};
        int plain = has_extension(wide_name);
        wchar_t *at = wide_search;
        for (;;) {
            wchar_t *end = wcschr(at, L';');
            size_t length = end ? (size_t)(end - at) : wcslen(at);
            if (length > 0 && at[0] == L'"' && at[length - 1] == L'"') {
                ++at;
                length -= 2;
            }
            for (size_t k = 0; k < sizeof extensions / sizeof extensions[0] && !found; ++k) {
                if (plain && k > 0)
                    break;
                size_t total = length + wcslen(wide_name) + wcslen(extensions[k]) + 2;
                wchar_t *candidate = malloc(total * sizeof(wchar_t));
                if (!candidate)
                    continue;
                if (length == 0)
                    swprintf(candidate, total, L"%ls%ls", wide_name, extensions[k]);
                else
                    swprintf(candidate, total, L"%.*ls\\%ls%ls", (int)length, at, wide_name, extensions[k]);
                if (is_file(candidate)) {
                    int bytes = WideCharToMultiByte(CP_UTF8, 0, candidate, -1, NULL, 0, NULL, NULL);
                    char *utf8 = bytes > 0 ? malloc((size_t)bytes) : NULL;
                    if (utf8 && WideCharToMultiByte(CP_UTF8, 0, candidate, -1, utf8, bytes, NULL, NULL) > 0) {
                        for (char *p = utf8; *p; ++p)
                            if (*p == '\\')
                                *p = '/';
                        lua_pushstring(L, utf8);
                        found = 1;
                    }
                    free(utf8);
                }
                free(candidate);
            }
            if (found || !end)
                break;
            at = end + 1;
        }
    }
    free(wide_name);
    free(wide_search);
    if (!found)
        lua_pushnil(L);
    return 1;
}

/* exec(path, argv, envp|nil, cwd|nil, func): Windows cannot replace a program: the new one runs to its end, sharing
 * this one's console, and its status becomes this process's. Returns only on failure. */
static int core_exec(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    const char *cwd = luaL_optstring(L, 4, NULL);
    const char *func = luaL_checkstring(L, 5);
    wchar_t *application = widen(path);
    wchar_t *cwd_wide = cwd ? widen(cwd) : NULL;
    wchar_t *line = command_line(L, 2);
    wchar_t *environment = lua_isnil(L, 3) ? NULL : environment_block(L, 3);
    int err = 0;
    if (!application || !line || (cwd && !cwd_wide) || (!lua_isnil(L, 3) && !environment))
        err = ENOMEM;
    fflush(NULL);
    PROCESS_INFORMATION info;
    memset(&info, 0, sizeof info);
    if (!err) {
        STARTUPINFOW startup;
        memset(&startup, 0, sizeof startup);
        startup.cb = sizeof startup;
        if (!CreateProcessW(application, line, NULL, NULL, TRUE, CREATE_UNICODE_ENVIRONMENT, environment, cwd_wide,
                            &startup, &info))
            err = errno_of(GetLastError());
    }
    free(application);
    free(cwd_wide);
    free(line);
    free(environment);
    if (err)
        return luna_std_fail_errno(L, func, path, err);
    WaitForSingleObject(info.hProcess, INFINITE);
    DWORD code = 1;
    GetExitCodeProcess(info.hProcess, &code);
    ExitProcess(code);
    return 0;
}

/* kill(pid, signal) -> true | nil, message, code: the process ends (there are no signals). */
static int core_kill(lua_State *L) {
    lua_Number pid = luaL_checknumber(L, 1);
    int sig = check_signal(L, 2);
    HANDLE process = OpenProcess(PROCESS_TERMINATE | (sig == 0 ? PROCESS_QUERY_LIMITED_INFORMATION : 0), FALSE,
                                 (DWORD)pid);
    if (!process) {
        lua_pushfstring(L, "%d", (int)pid);
        return luna_std_fail_errno(L, "process.kill", lua_tostring(L, -1),
                                   GetLastError() == ERROR_INVALID_PARAMETER ? ESRCH : EPERM);
    }
    int ok = sig == 0 || TerminateProcess(process, 128 + (UINT)sig);
    int err = ok ? 0 : errno_of(GetLastError());
    CloseHandle(process);
    if (!ok) {
        lua_pushfstring(L, "%d", (int)pid);
        return luna_std_fail_errno(L, "process.kill", lua_tostring(L, -1), err);
    }
    lua_pushboolean(L, 1);
    return 1;
}

int luna_process_core_open(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"close_stdin", child_close_stdin}, {"communicate", child_communicate}, {"kill", child_kill},
        {"lines", child_lines},             {"read", child_read},               {"running", child_running},
        {"wait", child_wait},               {"write", child_write},             {"line_step", child_line_step},
        {NULL, NULL},
    };
    luaL_newmetatable(L, CHILD_TYPE);
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_pushvalue(L, -1);
    lua_setfield(L, LUA_REGISTRYINDEX, "std.process.methods");
    lua_pushcclosure(L, child_index, 1);
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, child_gc);
    lua_setfield(L, -2, "__gc");
    lua_pop(L, 1);

    static const luaL_Reg functions[] = {
        {"exec", core_exec}, {"kill", core_kill}, {"spawn", core_spawn}, {"which", core_which}, {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    lua_getfield(L, LUA_REGISTRYINDEX, "std.process.methods");
    lua_setfield(L, -2, "methods");
    return 1;
}

