/*
 *  ___________________________________
 * / luna/src/std/process/native.c     \
 * |                                   |
 * | @std.process: native core (spawn, |
 * | pipes, signals)                   |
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
#define _GNU_SOURCE /* pipe2, posix_spawn_file_actions_addchdir_np, POSIX_SPAWN_SETSID */

#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/stat.h>
#ifdef __linux__
#include <sys/syscall.h>
#endif
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifdef __APPLE__
/* macOS has no pipe2: the same two descriptors, marked close-on-exec after the fact (nothing forks in between: the
 * child is made by posix_spawn, which closes them itself). */
static int luna_pipe2(int fds[2], int flags) {
    if (pipe(fds) != 0)
        return -1;
    if (flags & O_CLOEXEC) {
        fcntl(fds[0], F_SETFD, FD_CLOEXEC);
        fcntl(fds[1], F_SETFD, FD_CLOEXEC);
    }
    return 0;
}
#define pipe2 luna_pipe2
#endif

/* The native core of @std.process (internals/specs/std-process.md): spawning,
 * pipes, waiting, timeouts and signal forwarding. Options, results and the
 * public API are in process.lua. */

extern char **environ;

static double monotonic(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
}

/* --- Signal names ------------------------------------------------------------------ */

static const struct {
    int number;
    const char *name;
} SIGNALS[] = {
    {SIGHUP, "HUP"},   {SIGINT, "INT"},     {SIGQUIT, "QUIT"},     {SIGILL, "ILL"},   {SIGTRAP, "TRAP"},
    {SIGABRT, "ABRT"}, {SIGBUS, "BUS"},     {SIGFPE, "FPE"},       {SIGKILL, "KILL"}, {SIGUSR1, "USR1"},
    {SIGSEGV, "SEGV"}, {SIGUSR2, "USR2"},   {SIGPIPE, "PIPE"},     {SIGALRM, "ALRM"}, {SIGTERM, "TERM"},
    {SIGCHLD, "CHLD"}, {SIGCONT, "CONT"},   {SIGSTOP, "STOP"},     {SIGTSTP, "TSTP"}, {SIGTTIN, "TTIN"},
    {SIGTTOU, "TTOU"}, {SIGURG, "URG"},     {SIGXCPU, "XCPU"},     {SIGXFSZ, "XFSZ"}, {SIGVTALRM, "VTALRM"},
    {SIGPROF, "PROF"}, {SIGWINCH, "WINCH"}, {SIGIO, "IO"},         {SIGSYS, "SYS"},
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

/* A signal: a name ("TERM", "SIGTERM") or a number. Raises if unknown. */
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

/* --- Forwarding terminal signals to child process groups ------------------------------ */

/* Children with a timeout run in their own process group, which the
 * terminal's Ctrl-C does not reach. While any is alive, INT, TERM, HUP and
 * QUIT are forwarded to every such group, then Luna's previous disposition
 * is restored and the signal raised again, so Luna and the whole tree end
 * as they would without the groups. The handler only reads the array
 * (kill, sigaction and raise are async-signal-safe); it is changed with the
 * signals blocked. */
#define MAX_GROUPS 1024

static const int FORWARDED[] = {SIGINT, SIGTERM, SIGHUP, SIGQUIT};
#define FORWARDED_COUNT (sizeof(FORWARDED) / sizeof(FORWARDED[0]))
static struct sigaction previous[FORWARDED_COUNT];
static pid_t groups[MAX_GROUPS];
static volatile sig_atomic_t group_count;

static void forward(int sig);

/* Puts back the disposition a forwarded signal had, unless the program
 * changed it meanwhile (@std.signal): only `forward` is replaced. */
static void restore_forwarded(size_t i) {
    struct sigaction now;
    if (sigaction(FORWARDED[i], NULL, &now) == 0 && now.sa_handler == forward)
        sigaction(FORWARDED[i], &previous[i], NULL);
}

static void forward(int sig) {
    for (int i = 0; i < group_count; ++i)
        kill(-groups[i], sig);
    for (size_t i = 0; i < FORWARDED_COUNT; ++i) {
        if (FORWARDED[i] == sig)
            restore_forwarded(i);
    }
    raise(sig); /* pending until this handler returns, then as before */
}

static void block_forwarded(sigset_t *old) {
    sigset_t set;
    sigemptyset(&set);
    for (size_t i = 0; i < FORWARDED_COUNT; ++i)
        sigaddset(&set, FORWARDED[i]);
    sigprocmask(SIG_BLOCK, &set, old);
}

/* Both are called with the forwarded signals blocked, and under `groups_lock`:
 * threads (async.thread) may spawn too. Signals reach only the program's
 * main thread (threads block them), so the handler never runs inside an
 * update made by that thread; one made by another thread can make it signal
 * a group twice or miss one that is being removed, nothing worse. */
static pthread_mutex_t groups_lock = PTHREAD_MUTEX_INITIALIZER;

static void register_group(pid_t pgid) {
    pthread_mutex_lock(&groups_lock);
    if (group_count == MAX_GROUPS) {
        pthread_mutex_unlock(&groups_lock);
        return;
    }
    if (group_count == 0) {
        struct sigaction action;
        memset(&action, 0, sizeof(action));
        action.sa_handler = forward;
        sigemptyset(&action.sa_mask);
        for (size_t i = 0; i < FORWARDED_COUNT; ++i)
            sigaction(FORWARDED[i], &action, &previous[i]);
    }
    groups[group_count] = pgid;
    group_count = group_count + 1;
    pthread_mutex_unlock(&groups_lock);
}

static void unregister_group(pid_t pgid) {
    pthread_mutex_lock(&groups_lock);
    for (int i = 0; i < group_count; ++i) {
        if (groups[i] != pgid)
            continue;
        groups[i] = groups[group_count - 1];
        group_count = group_count - 1;
        if (group_count == 0) {
            for (size_t j = 0; j < FORWARDED_COUNT; ++j)
                restore_forwarded(j);
        }
        break;
    }
    pthread_mutex_unlock(&groups_lock);
}

/* --- Children ----------------------------------------------------------------------- */

#define CHILD_TYPE "std.process.child"

typedef struct {
    char *data;
    size_t size, capacity;
} Buffer;

/* The deadline: TERM to the child (its group), then KILL after `grace`. */
typedef struct {
    double deadline; /* 0: none */
    double grace;
    int kill;        /* stop the child at the deadline (run); else just return (wait) */
    double kill_at;  /* when TERM was sent: when KILL goes */
    int term_sent, kill_sent;
} Deadline;

typedef struct {
    pid_t pid;
    int pidfd;          /* readable when the child ends; -1: none (old kernel) */
    int in, out, err;   /* our ends of the pipes; -1: none or closed */
    int capture_out;    /* stdout/stderr are captured into the buffers (not "pipe") */
    int capture_err;
    int stdin_pipe;     /* opened with "pipe": for write, read and lines */
    int stdout_pipe;
    int group;          /* in its own process group (registered for forwarding) */
    int foreground;     /* its group owns the terminal until it is reaped */
    int detached;
    int reaped;
    int status;
    int timed_out;
    double cpu;          /* user + system CPU seconds, once reaped */
    double started;
    Buffer stdout_buffer, stderr_buffer;
    Buffer pending;      /* read from a "pipe" stdout, not consumed yet */
    size_t pending_at;   /* consumed bytes at the start of `pending` */
    /* A wait done in steps (process.lua under @std.async) keeps its state
     * here between steps: the deadline, the input written so far. */
    Deadline step;
    size_t written;
    double read_deadline;
} Child;

/* What a step would wait for: descriptors ('r' or 'w') and milliseconds
 * (-1: no limit). */
typedef struct {
    int fds[4];
    char modes[4];
    int n;
    int ms;
} Want;

#define WOULD_BLOCK (-1)

/* Pushes a step's answer: false, {fd, "r"|"w", ...}, seconds | nil. */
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

static void close_fd(int *fd) {
    if (*fd >= 0) {
        close(*fd);
        *fd = -1;
    }
}

/* write(2) without SIGPIPE: the signal is blocked for the call and, if the
 * pipe was closed, consumed, so Luna never dies of it and its disposition
 * is never changed. */
static ssize_t write_quietly(int fd, const char *data, size_t size) {
    sigset_t pipe_set, old;
    sigemptyset(&pipe_set);
    sigaddset(&pipe_set, SIGPIPE);
    sigprocmask(SIG_BLOCK, &pipe_set, &old);
    ssize_t n = write(fd, data, size);
    int err = errno;
    if (n < 0 && err == EPIPE && !sigismember(&old, SIGPIPE)) {
#ifdef __APPLE__
        /* (no sigtimedwait here: the signal is pending, so sigwait takes it at once) */
        sigset_t pending;
        sigpending(&pending);
        if (sigismember(&pending, SIGPIPE)) {
            int taken;
            sigwait(&pipe_set, &taken);
        }
#else
        struct timespec zero = {0, 0};
        sigtimedwait(&pipe_set, NULL, &zero);
#endif
    }
    sigprocmask(SIG_SETMASK, &old, NULL);
    errno = err;
    return n;
}

static void signal_child(Child *child, int sig) {
    if (!child->reaped)
        kill(child->group ? -child->pid : child->pid, sig);
}

/* Gives the terminal (descriptor 0) to `pgid`, or back to it. The caller
 * must not be in the terminal's foreground, so SIGTTOU is blocked for the
 * call, as a shell does. */
static void give_terminal(pid_t pgid) {
    sigset_t block, old;
    sigemptyset(&block);
    sigaddset(&block, SIGTTOU);
    pthread_sigmask(SIG_BLOCK, &block, &old);
    tcsetpgrp(0, pgid);
    pthread_sigmask(SIG_SETMASK, &old, NULL);
}

/* The terminal goes back to Luna's group, but only from the child's: a
 * terminal that someone else holds (Luna in the background, a shell that took
 * it) is not Luna's to take. */
static void take_terminal_back(Child *child) {
    if (tcgetpgrp(0) == child->pid)
        give_terminal(getpgrp());
}

/* The foreground child stopped (^Z, SIGTTIN, SIGTTOU, SIGSTOP), as a shell's
 * job control sees it: Luna takes the terminal back and stops itself, so the
 * shell that started Luna sees its job stopped (SIGTSTP to Luna's own group
 * with the default action, whatever the program set). When Luna is continued
 * the terminal goes to the child's group again, if Luna has it, and the child
 * continues. */
static void handle_stop(Child *child) {
    take_terminal_back(child);
    struct sigaction dfl, old;
    memset(&dfl, 0, sizeof dfl);
    dfl.sa_handler = SIG_DFL;
    sigemptyset(&dfl.sa_mask);
    sigaction(SIGTSTP, &dfl, &old);
    sigset_t tstp, mask;
    sigemptyset(&tstp);
    sigaddset(&tstp, SIGTSTP);
    pthread_sigmask(SIG_UNBLOCK, &tstp, &mask);
    kill(0, SIGTSTP); /* returns when the shell continues Luna */
    pthread_sigmask(SIG_SETMASK, &mask, NULL);
    sigaction(SIGTSTP, &old, NULL);
    if (tcgetpgrp(0) == getpgrp())
        give_terminal(child->pid);
    kill(-child->pid, SIGCONT);
}

static void mark_reaped(Child *child, int status) {
    child->reaped = 1;
    child->status = status;
    close_fd(&child->pidfd);
    if (child->foreground) {
        child->foreground = 0;
        take_terminal_back(child);
    }
    if (child->group) {
        sigset_t old;
        block_forwarded(&old);
        unregister_group(child->pid);
        sigprocmask(SIG_SETMASK, &old, NULL);
    }
}

/* Reaps the child if it ended. Returns 1 when reaped. */
static int try_reap(Child *child, int block) {
    if (child->reaped)
        return 1;
    int status;
    pid_t done;
    struct rusage usage;
    memset(&usage, 0, sizeof usage);
    /* Only a foreground child is waited for with WUNTRACED: it is the one that can
     * be stopped by the terminal. The others behave as ever. */
    int flags = (block ? 0 : WNOHANG) | (child->foreground ? WUNTRACED : 0);
    for (;;) {
        do {
            done = wait4(child->pid, &status, flags, &usage);
        } while (done < 0 && errno == EINTR);
        if (done != child->pid || !WIFSTOPPED(status))
            break;
        handle_stop(child);
        if (!block)
            return 0;
    }
    if (done == child->pid) {
        child->cpu = (double)usage.ru_utime.tv_sec + (double)usage.ru_utime.tv_usec / 1e6 +
                     (double)usage.ru_stime.tv_sec + (double)usage.ru_stime.tv_usec / 1e6;
        mark_reaped(child, status);
        return 1;
    }
    return 0;
}

/* Acts on the deadline; returns 1 when a non-killing deadline passed. */
static int check_deadline(Child *child, Deadline *d) {
    if (!d->deadline)
        return 0;
    double now = monotonic();
    if (now < d->deadline)
        return 0;
    if (!d->kill)
        return 1;
    if (!d->term_sent) {
        signal_child(child, SIGTERM);
        d->term_sent = 1;
        d->kill_at = now + d->grace;
        child->timed_out = 1;
    } else if (!d->kill_sent && now >= d->kill_at) {
        signal_child(child, SIGKILL);
        d->kill_sent = 1;
    }
    return 0;
}

/* Milliseconds until the next deadline event, or -1 for none. */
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

/* Feeds `input` to stdin (then closes it) and drains the captured outputs
 * until they end, then waits for the child, honoring the deadline.
 * Returns 0, 1 when a non-killing deadline passed first, or an errno. With
 * `want`, it never blocks: WOULD_BLOCK and what it would wait for. */
static int drain(Child *child, const char *input, size_t input_size, Deadline *d, Want *want) {
    size_t *written = &child->written;
    char chunk[65536];
    for (;;) {
        struct pollfd fds[3];
        int n = 0, in_at = -1, out_at = -1, err_at = -1;
        if (child->in >= 0 && input) {
            in_at = n;
            fds[n++] = (struct pollfd){child->in, POLLOUT, 0};
        }
        if (child->out >= 0 && child->capture_out) {
            out_at = n;
            fds[n++] = (struct pollfd){child->out, POLLIN, 0};
        }
        if (child->err >= 0 && child->capture_err) {
            err_at = n;
            fds[n++] = (struct pollfd){child->err, POLLIN, 0};
        }
        if (n == 0)
            break;
        int ready = poll(fds, (nfds_t)n, want ? 0 : next_wait(d, -1));
        if (ready < 0 && errno != EINTR)
            return errno;
        if (check_deadline(child, d))
            return 1;
        if (ready == 0 && want) {
            want->n = n;
            for (int i = 0; i < n; ++i) {
                want->fds[i] = fds[i].fd;
                want->modes[i] = fds[i].events == POLLOUT ? 'w' : 'r';
            }
            want->ms = next_wait(d, -1);
            return WOULD_BLOCK;
        }
        if (ready <= 0)
            continue;
        if (in_at >= 0 && fds[in_at].revents) {
            ssize_t w = write_quietly(child->in, input + *written, input_size - *written);
            if (w > 0)
                *written += (size_t)w;
            if ((w < 0 && errno != EAGAIN && errno != EINTR) || *written == input_size)
                close_fd(&child->in); /* done, or the child closed its stdin */
        }
        int *ends[2] = {&child->out, &child->err};
        int at[2] = {out_at, err_at};
        Buffer *buffers[2] = {&child->stdout_buffer, &child->stderr_buffer};
        for (int k = 0; k < 2; ++k) {
            if (at[k] < 0 || !fds[at[k]].revents)
                continue;
            ssize_t r = read(*ends[k], chunk, sizeof(chunk));
            if (r > 0) {
                if (buffer_add(buffers[k], chunk, (size_t)r) != 0)
                    return ENOMEM;
            } else if (r == 0 || (errno != EAGAIN && errno != EINTR)) {
                close_fd(ends[k]);
            }
        }
    }
    if (input)
        close_fd(&child->in);
    /* Every captured output ended: wait for the exit itself. */
    while (!try_reap(child, !want && (d->deadline == 0 || (d->kill && d->kill_sent)))) {
        if (check_deadline(child, d))
            return 1;
        if (want) {
            /* The pidfd says when it ends; without one, look again soon. */
            want->n = 0;
            if (child->pidfd >= 0) {
                want->fds[want->n] = child->pidfd;
                want->modes[want->n++] = 'r';
            }
            /* The pidfd does not tell of a stop: a foreground child is looked at often. */
            want->ms = next_wait(d, child->pidfd >= 0 ? (child->foreground ? 50 : -1) : 5);
            return WOULD_BLOCK;
        }
        int ms = next_wait(d, 5);
        struct timespec pause = {ms / 1000, (long)(ms % 1000) * 1000000L};
        nanosleep(&pause, NULL);
    }
    return 0;
}

static void push_buffer(lua_State *L, Buffer *b) {
    lua_pushlstring(L, b->data ? b->data : "", b->size);
}

/* The result table of a reaped child. */
static void push_result(lua_State *L, Child *child) {
    lua_createtable(L, 0, 8);
    int exited = WIFEXITED(child->status);
    lua_pushboolean(L, exited && WEXITSTATUS(child->status) == 0);
    lua_setfield(L, -2, "ok");
    if (exited) {
        lua_pushinteger(L, WEXITSTATUS(child->status));
        lua_setfield(L, -2, "code");
    } else if (WIFSIGNALED(child->status)) {
        push_signal_name(L, WTERMSIG(child->status));
        lua_setfield(L, -2, "signal");
        lua_pushinteger(L, WTERMSIG(child->status));
        lua_setfield(L, -2, "signal_number");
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
    lua_pushinteger(L, child->pid);
    lua_setfield(L, -2, "pid");
}

static Child *check_child(lua_State *L) {
    return (Child *)luaL_checkudata(L, 1, CHILD_TYPE);
}

/* A method's last argument for a wait done in steps: nil (block), true (the
 * first step) or "more" (the next ones, which keep the first's deadline). */
enum { STEP_NONE, STEP_FIRST, STEP_MORE };

static int step_mode(lua_State *L, int index) {
    if (lua_isnoneornil(L, index))
        return STEP_NONE;
    return lua_type(L, index) == LUA_TSTRING ? STEP_MORE : STEP_FIRST;
}

/* child:communicate(input, timeout, grace, func, step) -> result | nil, message, code:
 * run's wait: feeds input, captures, and stops the child at the deadline.
 * In steps: false, {fd, mode, ...}, seconds when it would block. */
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

/* child:wait(timeout, func, step) -> result | nil, message, "timeout" (still
 * running); without a timeout it waits for the end, with 0 it only asks. */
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

/* child:kill(signal) -> true | nil, message, code */
static int child_kill(lua_State *L) {
    Child *child = check_child(L);
    int sig = lua_isnoneornil(L, 2) ? SIGTERM : check_signal(L, 2);
    if (child->reaped || try_reap(child, 0))
        return luna_std_fail(L, "child:kill", "not_found", "process %d has ended", (int)child->pid);
    if (kill(child->group ? -child->pid : child->pid, sig) != 0)
        return luna_std_fail_errno(L, "child:kill", "kill", errno);
    lua_pushboolean(L, 1);
    return 1;
}

/* child:running() -> boolean */
static int child_running(lua_State *L) {
    Child *child = check_child(L);
    lua_pushboolean(L, !try_reap(child, 0));
    return 1;
}

/* --- Streams of spawn ("pipe") --------------------------------------------------------- */

static void need_pipe(lua_State *L, int fd, const char *what, const char *method) {
    if (fd < 0)
        luaL_error(L, "child:%s: %s is not a pipe (open it with %s = \"pipe\")", method, what, what);
}

/* child:write(data, step) -> true | nil, message, code: blocks until written
 * (in steps: false, {fd, "w"}, nil while stdin is full). */
static int child_write(lua_State *L) {
    Child *child = check_child(L);
    size_t size;
    const char *data = luaL_checklstring(L, 2, &size);
    int step = step_mode(L, 3);
    need_pipe(L, child->stdin_pipe ? 0 : -1, "stdin", "write");
    if (child->in < 0)
        return luna_std_fail(L, "child:write", "invalid", "stdin is closed");
    size_t *done = &child->written;
    if (step != STEP_MORE)
        *done = 0;
    while (*done < size) {
        struct pollfd p = {child->in, POLLOUT, 0};
        int ready = poll(&p, 1, step ? 0 : -1);
        if (ready == 0 && step) {
            Want want = {{child->in}, {'w'}, 1, -1};
            return push_want(L, &want);
        }
        if (ready < 0 && errno != EINTR)
            return luna_std_fail_errno(L, "child:write", "stdin", errno);
        ssize_t n = write_quietly(child->in, data + *done, size - *done);
        if (n > 0)
            *done += (size_t)n;
        else if (n < 0 && errno != EAGAIN && errno != EINTR)
            return luna_std_fail_errno(L, "child:write", "stdin", errno);
    }
    lua_pushboolean(L, 1);
    return 1;
}

/* child:close_stdin() -> true: the program sees the end of its input. */
static int child_close_stdin(lua_State *L) {
    Child *child = check_child(L);
    close_fd(&child->in);
    lua_pushboolean(L, 1);
    return 1;
}

/* Reads more of stdout into `pending`, waiting until something arrives
 * (at most `deadline`, a monotonic time; 0: no limit). Returns 1, 0 at the
 * end, -1 on error (errno), -2 when the deadline passed; in steps, -3 when
 * it would wait. */
static int fill(Child *child, double deadline, int step) {
    char chunk[65536];
    for (;;) {
        int ms = -1;
        if (deadline > 0) {
            double left = deadline - monotonic();
            if (left <= 0)
                return -2;
            ms = (int)(left * 1000) + 1;
        }
        struct pollfd p = {child->out, POLLIN, 0};
        int ready = poll(&p, 1, step ? 0 : ms);
        if (ready < 0 && errno != EINTR)
            return -1;
        if (ready == 0)
            return step ? -3 : -2;
        ssize_t n = read(child->out, chunk, sizeof(chunk));
        if (n > 0) {
            if (child->pending_at > 0 && child->pending_at == child->pending.size)
                child->pending.size = child->pending_at = 0;
            if (buffer_add(&child->pending, chunk, (size_t)n) != 0) {
                errno = ENOMEM;
                return -1;
            }
            return 1;
        }
        if (n == 0) {
            close_fd(&child->out);
            return 0;
        }
        if (errno != EAGAIN && errno != EINTR)
            return -1;
    }
}

static size_t available(const Child *child) {
    return child->pending.size - child->pending_at;
}

/* child:read(n?, timeout?, step?) -> up to n bytes (what is available,
 * waiting for at least one, at most `timeout` seconds) | nil at the end
 * | nil, message, code ("timeout" when nothing arrived in time) */
static int child_read(lua_State *L) {
    Child *child = check_child(L);
    lua_Integer n = luaL_optinteger(L, 2, 0);
    luaL_argcheck(L, n >= 0, 2, "must be 0 or more");
    double timeout = luaL_optnumber(L, 3, -1);
    int step = step_mode(L, 4);
    need_pipe(L, child->stdout_pipe ? 0 : -1, "stdout", "read");
    if (step != STEP_MORE)
        child->read_deadline = timeout >= 0 ? monotonic() + (timeout > 0 ? timeout : 1e-9) : 0;
    if (available(child) == 0 && child->out >= 0) {
        int result = fill(child, child->read_deadline, step);
        if (result == -3) {
            double left = child->read_deadline > 0 ? child->read_deadline - monotonic() : -1;
            Want want = {{child->out}, {'r'}, 1, left < 0 ? -1 : (int)(left * 1000) + 1};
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

/* The next line of stdout without its '\n', pushed; 0 at the end (nothing
 * pushed); -1 on error (errno); in steps, -3 when it would wait. */
static int next_line(lua_State *L, Child *child, int step) {
    for (;;) {
        const char *start = child->pending.data ? child->pending.data + child->pending_at : NULL;
        const char *newline = start ? memchr(start, '\n', available(child)) : NULL;
        if (newline) {
            lua_pushlstring(L, start, (size_t)(newline - start));
            child->pending_at += (size_t)(newline - start) + 1;
            return 1;
        }
        if (child->out < 0) {
            if (available(child) == 0)
                return 0;
            lua_pushlstring(L, start, available(child)); /* a last line without '\n' */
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

/* child:lines() -> iterator over the lines of stdout (raises on a read error) */
/* child:line_step() -> the next line of stdout | nil at the end | false,
 * {fd, "r"}, nil when it would wait (for process.lua's lines in steps) */
static int child_line_step(lua_State *L) {
    Child *child = check_child(L);
    need_pipe(L, child->stdout_pipe ? 0 : -1, "stdout", "lines");
    int result = next_line(L, child, 1);
    if (result == -3) {
        Want want = {{child->out}, {'r'}, 1, -1};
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
    need_pipe(L, child->stdout_pipe ? 0 : -1, "stdout", "lines");
    lua_pushvalue(L, 1);
    lua_pushcclosure(L, lines_next, 1);
    return 1;
}

static int child_gc(lua_State *L) {
    Child *child = check_child(L);
    if (!child->reaped && !child->detached) {
        signal_child(child, SIGKILL);
        try_reap(child, 1);
    }
    close_fd(&child->in);
    close_fd(&child->out);
    close_fd(&child->err);
    close_fd(&child->pidfd);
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
        lua_pushinteger(L, child->pid);
        return 1;
    }
    lua_pushvalue(L, 2);
    lua_rawget(L, lua_upvalueindex(1));
    return 1;
}

/* --- Spawning ----------------------------------------------------------------------- */

/* Marks every inherited descriptor close-on-exec, so a child only gets its
 * 0, 1 and 2 (files opened by io.open are not O_CLOEXEC). */
static void cloexec_all(void) {
    DIR *dir = opendir("/proc/self/fd");
    if (!dir) {
        long max = sysconf(_SC_OPEN_MAX);
        for (int fd = 3; fd < (max > 0 && max < 65536 ? max : 1024); ++fd)
            fcntl(fd, F_SETFD, FD_CLOEXEC);
        return;
    }
    int own = dirfd(dir);
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        int fd = atoi(entry->d_name);
        if (fd > 2 && fd != own) {
            int flags = fcntl(fd, F_GETFD);
            if (flags >= 0 && !(flags & FD_CLOEXEC))
                fcntl(fd, F_SETFD, flags | FD_CLOEXEC);
        }
    }
    closedir(dir);
}

/* An array of strings at `index` as a NULL-terminated argv (Lua strings,
 * alive while the table is). */
static const char **string_array(lua_State *L, int index) {
    int count = (int)lua_objlen(L, index);
    const char **array = (const char **)lua_newuserdata(L, sizeof(char *) * (size_t)(count + 1));
    for (int i = 1; i <= count; ++i) {
        lua_rawgeti(L, index, i);
        array[i - 1] = lua_tostring(L, -1);
        lua_pop(L, 1);
    }
    array[count] = NULL;
    return array;
}

enum { STREAM_INHERIT, STREAM_NULL, STREAM_PIPE, STREAM_CAPTURE, STREAM_STDOUT };

static int stream_mode(lua_State *L, int index) {
    static const char *const names[] = {"inherit", "null", "pipe", "capture", "stdout", NULL};
    return luaL_checkoption(L, index, NULL, names);
}

/* spawn(path, argv, envp|nil, cwd|nil, stdin, stdout, stderr, group, detach, func,
 *       files|nil, foreground) -> child | nil, message, code; `files` are descriptors the
 * child gets as 3, 4… */
static int core_spawn(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    const char *cwd = luaL_optstring(L, 4, NULL);
    int modes[3] = {stream_mode(L, 5), stream_mode(L, 6), stream_mode(L, 7)};
    int group = lua_toboolean(L, 8);
    int detached = lua_toboolean(L, 9);
    int foreground = lua_toboolean(L, 12);
    const char *func = luaL_checkstring(L, 10);
    const char **argv = string_array(L, 2);
    const char **envp = lua_isnil(L, 3) ? NULL : string_array(L, 3);
    struct stat info;
    if (cwd && stat(cwd, &info) != 0)
        return luna_std_fail_errno(L, func, cwd, errno);
    if (cwd && !S_ISDIR(info.st_mode))
        return luna_std_fail_errno(L, func, cwd, ENOTDIR);
    if (stat(path, &info) != 0)
        return luna_std_fail_errno(L, func, path, errno);
    if (S_ISDIR(info.st_mode) || access(path, X_OK) != 0)
        return luna_std_fail_errno(L, func, path, EACCES);
    /* Each passed descriptor is first copied above any target (>= 100), so
     * the dup2s into 3, 4… cannot overwrite one another's source. */
    int passed[64], npassed = 0;
    if (lua_istable(L, 11)) {
        int n = (int)lua_objlen(L, 11);
        if (n > 64)
            return luaL_argerror(L, 11, "at most 64 descriptors");
        for (int i = 1; i <= n; ++i) { /* all checked before any is copied (no leak on an error) */
            lua_rawgeti(L, 11, i);
            luaL_checkinteger(L, -1);
            lua_pop(L, 1);
        }
        for (int i = 1; i <= n; ++i) {
            lua_rawgeti(L, 11, i);
            int fd = (int)luaL_checkinteger(L, -1);
            lua_pop(L, 1);
            int copy = fcntl(fd, F_DUPFD_CLOEXEC, 100);
            if (copy < 0) {
                int e = errno;
                for (int k = 0; k < npassed; ++k)
                    close(passed[k]);
                return luna_std_fail_errno(L, func, "files", e);
            }
            passed[npassed++] = copy;
        }
    }

    Child *child = (Child *)lua_newuserdata(L, sizeof(Child));
    memset(child, 0, sizeof(*child));
    child->in = child->out = child->err = child->pidfd = -1;
    child->pid = -1;
    child->reaped = 1; /* until it exists */
    luaL_getmetatable(L, CHILD_TYPE);
    lua_setmetatable(L, -2);

    int pipes[3][2] = {{-1, -1}, {-1, -1}, {-1, -1}};
    int err = 0;
    for (int i = 0; i < 3 && !err; ++i) {
        if ((modes[i] == STREAM_PIPE || modes[i] == STREAM_CAPTURE) && pipe2(pipes[i], O_CLOEXEC) != 0)
            err = errno;
    }
    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attr;
    posix_spawn_file_actions_init(&actions);
    posix_spawnattr_init(&attr);
    for (int i = 0; i < 3 && !err; ++i) {
        if (modes[i] == STREAM_PIPE || modes[i] == STREAM_CAPTURE)
            posix_spawn_file_actions_adddup2(&actions, pipes[i][i == 0 ? 0 : 1], i);
        else if (modes[i] == STREAM_NULL)
            posix_spawn_file_actions_addopen(&actions, i, "/dev/null", i == 0 ? O_RDONLY : O_WRONLY, 0);
        else if (modes[i] == STREAM_STDOUT)
            posix_spawn_file_actions_adddup2(&actions, 1, 2);
    }
    for (int i = 0; i < npassed; ++i)
        posix_spawn_file_actions_adddup2(&actions, passed[i], 3 + i); /* dup2 clears close-on-exec */
    if (cwd)
        posix_spawn_file_actions_addchdir_np(&actions, cwd);
    /* The child starts with no blocked signals and default dispositions. */
    sigset_t empty, defaults;
    sigemptyset(&empty);
    sigemptyset(&defaults);
    for (size_t i = 0; i < FORWARDED_COUNT; ++i)
        sigaddset(&defaults, FORWARDED[i]);
    sigaddset(&defaults, SIGPIPE);
    short flags = POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF;
    if (detached)
        flags |= POSIX_SPAWN_SETSID;
    else if (group)
        flags |= POSIX_SPAWN_SETPGROUP;
    posix_spawnattr_setflags(&attr, flags);
    posix_spawnattr_setsigmask(&attr, &empty);
    posix_spawnattr_setsigdefault(&attr, &defaults);
    posix_spawnattr_setpgroup(&attr, 0);

    if (!err) {
        cloexec_all();
        /* The group is registered before a signal can be delivered. */
        sigset_t old;
        block_forwarded(&old);
        pid_t pid;
        err = posix_spawn(&pid, path, &actions, &attr, (char *const *)argv,
                          envp ? (char *const *)envp : environ);
        if (!err) {
            child->pid = pid;
            child->reaped = 0;
            child->started = monotonic();
            child->detached = detached;
            child->group = group && !detached;
            if (child->group)
                register_group(pid);
            /* The terminal goes to the child's group only when Luna owns it
             * (not in the background) and the child reads it. The group may
             * have been stopped by SIGTTIN/SIGTTOU before it got it: CONT. */
            if (foreground && child->group && modes[0] == STREAM_INHERIT && isatty(0) &&
                tcgetpgrp(0) == getpgrp()) {
                give_terminal(pid);
                child->foreground = 1;
                kill(-pid, SIGCONT);
            }
#ifdef SYS_pidfd_open
            child->pidfd = (int)syscall(SYS_pidfd_open, pid, 0); /* close-on-exec */
#endif
        }
        sigprocmask(SIG_SETMASK, &old, NULL);
    }
    posix_spawn_file_actions_destroy(&actions);
    posix_spawnattr_destroy(&attr);
    for (int i = 0; i < npassed; ++i)
        close(passed[i]);
    /* Our ends stay; the child's ends close here. */
    for (int i = 0; i < 3; ++i) {
        int ours = i == 0 ? 1 : 0;
        close_fd(&pipes[i][1 - ours]);
        if (err)
            close_fd(&pipes[i][ours]);
        else if (pipes[i][ours] >= 0)
            fcntl(pipes[i][ours], F_SETFL, fcntl(pipes[i][ours], F_GETFL) | O_NONBLOCK);
    }
    if (err)
        return luna_std_fail_errno(L, func, path, err);
    child->in = pipes[0][1];
    child->out = pipes[1][0];
    child->err = pipes[2][0];
    child->capture_out = modes[1] == STREAM_CAPTURE;
    child->capture_err = modes[2] == STREAM_CAPTURE;
    child->stdin_pipe = modes[0] == STREAM_PIPE;
    child->stdout_pipe = modes[1] == STREAM_PIPE;
    return 1;
}

/* which(name, PATH) -> absolute or relative path | nil: execvp's rules
 * (an empty component is the current directory), only regular files that
 * are executable. */
static int core_which(lua_State *L) {
    const char *name = luaL_checkstring(L, 1);
    const char *search = luaL_checkstring(L, 2);
    size_t name_len = strlen(name);
    const char *start = search;
    for (;;) {
        const char *end = strchr(start, ':');
        size_t len = end ? (size_t)(end - start) : strlen(start);
        char candidate[PATH_MAX];
        int n = len == 0 ? snprintf(candidate, sizeof(candidate), "%s", name)
                         : snprintf(candidate, sizeof(candidate), "%.*s/%s", (int)len, start, name);
        struct stat info;
        if (n > 0 && (size_t)n < sizeof(candidate) && name_len > 0 && stat(candidate, &info) == 0 &&
            S_ISREG(info.st_mode) && access(candidate, X_OK) == 0) {
            lua_pushstring(L, candidate);
            return 1;
        }
        if (!end)
            break;
        start = end + 1;
    }
    lua_pushnil(L);
    return 1;
}

/* exec(path, argv, envp|nil, cwd|nil, func): replaces the program; returns
 * only on failure (the current directory is restored then). */
static int core_exec(lua_State *L) {
    const char *path = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    const char *cwd = luaL_optstring(L, 4, NULL);
    const char *func = luaL_checkstring(L, 5);
    const char **argv = string_array(L, 2);
    const char **envp = lua_isnil(L, 3) ? NULL : string_array(L, 3);
    fflush(NULL);
    int here = -1;
    if (cwd) {
        here = open(".", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
        if (chdir(cwd) != 0) {
            int err = errno;
            close_fd(&here);
            return luna_std_fail_errno(L, func, cwd, err);
        }
    }
    execve(path, (char *const *)argv, envp ? (char *const *)envp : environ);
    int err = errno;
    if (here >= 0) {
        if (fchdir(here) != 0) {
            /* nothing better to do: the exec error is the one reported */
        }
        close_fd(&here);
    }
    return luna_std_fail_errno(L, func, path, err);
}

/* kill(pid, signal) -> true | nil, message, code */
static int core_kill(lua_State *L) {
    lua_Number pid = luaL_checknumber(L, 1);
    int sig = check_signal(L, 2);
    if (kill((pid_t)pid, sig) != 0) {
        lua_pushfstring(L, "%d", (int)pid);
        return luna_std_fail_errno(L, "process.kill", lua_tostring(L, -1), errno);
    }
    lua_pushboolean(L, 1);
    return 1;
}

int luaopen_std_process_native(lua_State *L) {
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
    /* The child's methods, for process.lua to wrap. */
    lua_getfield(L, LUA_REGISTRYINDEX, "std.process.methods");
    lua_setfield(L, -2, "methods");
    return 1;
}

#endif /* !_WIN32: win32.c */
