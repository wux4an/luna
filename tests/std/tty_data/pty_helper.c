/* tests/std/tty_test.lua's helper: runs a command on a new pseudo-terminal
 * of COLS x ROWS as its controlling terminal. When the command writes the
 * byte 0x01 (it is ready), the helper writes INPUT to the terminal and,
 * unless SIGNAL is 0, sends it that signal. Prints what the command wrote
 * (without 0x01), then "\n--\nstatus=exit:N|signal:N\ntermios=same|changed\n":
 * whether the terminal's settings after the command equal those before.
 *
 * Job mode (environment PTY_JOB=1): the helper plays a shell. The command is
 * a job in a process group of its own, in the terminal's foreground, and the
 * helper waits for it with WUNTRACED. When the job stops (^Z reaching a
 * descendant, and the job stopping itself in turn), it checks that the job's
 * group has the terminal back, prints "[stopped]" (or "[stopped; terminal not
 * returned]"), and continues the job with the terminal, as `fg` does. The job's
 * status is the helper's own: it exits with the job's code, or dies of the
 * job's signal. PTY_AFTER is written to the terminal after the stop: at once,
 * or, with PTY_AFTER_TICK=1, when the job writes the byte 0x02 after it.
 * The bytes 0x02 are not printed.
 *
 * PTY_PAUSE_MS=N writes INPUT in pieces split at each '|', N milliseconds apart.
 *
 * usage: pty_helper COLS ROWS INPUT SIGNAL command [args...] */
#include <errno.h>
#include <poll.h>
#ifdef __APPLE__
/* (libSystem has openpty; luna's macOS headers have no <util.h> to declare it) */
struct termios;
struct winsize;
int openpty(int *, int *, char *, const struct termios *, const struct winsize *);
#else
#include <pty.h>
#endif
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

static int same(const struct termios *a, const struct termios *b) {
    return a->c_iflag == b->c_iflag && a->c_oflag == b->c_oflag && a->c_cflag == b->c_cflag &&
           a->c_lflag == b->c_lflag && memcmp(a->c_cc, b->c_cc, sizeof a->c_cc) == 0;
}

int main(int argc, char **argv) {
    if (argc < 6) {
        fprintf(stderr, "usage: pty_helper COLS ROWS INPUT SIGNAL command [args...]\n");
        return 2;
    }
    struct winsize size = {.ws_col = (unsigned short)atoi(argv[1]), .ws_row = (unsigned short)atoi(argv[2])};
    const char *input = argv[3];
    int sig = atoi(argv[4]);
    int master, slave;
    if (openpty(&master, &slave, NULL, NULL, &size) != 0) {
        perror("openpty");
        return 2;
    }
    /* (zeroed: libc fills only the kernel's 19 control characters, and same() compares all of them) */
    struct termios before, after;
    memset(&before, 0, sizeof before);
    memset(&after, 0, sizeof after);
    tcgetattr(slave, &before);
    int job_mode = getenv("PTY_JOB") != NULL;
    const char *later = getenv("PTY_AFTER");
    int tick = getenv("PTY_AFTER_TICK") != NULL, after_sent = 0, stopped = 0;
    pid_t pid = fork();
    if (pid == 0) {
        setsid();
        ioctl(slave, TIOCSCTTY, 0);
        if (job_mode) {
            pid_t job = fork();
            if (job == 0) {
                setpgid(0, 0);
                dup2(slave, 0);
                dup2(slave, 1);
                dup2(slave, 2);
                close(master);
                if (slave > 2)
                    close(slave);
                execv(argv[5], argv + 5);
                _exit(127);
            }
            setpgid(job, job);
            signal(SIGTTOU, SIG_IGN); /* a shell in the background still sets the terminal's group */
            tcsetpgrp(slave, job);
            int st;
            for (;;) {
                if (waitpid(job, &st, WUNTRACED) < 0)
                    _exit(126);
                if (!WIFSTOPPED(st))
                    break;
                char mark = tcgetpgrp(slave) == job ? '\4' : '\5';
                write(slave, &mark, 1);
                tcsetpgrp(slave, job);
                kill(-job, SIGCONT);
            }
            if (WIFSIGNALED(st)) {
                signal(WTERMSIG(st), SIG_DFL);
                kill(getpid(), WTERMSIG(st));
                _exit(128 + WTERMSIG(st));
            }
            _exit(WEXITSTATUS(st));
        }
        dup2(slave, 0);
        dup2(slave, 1);
        dup2(slave, 2);
        close(master);
        if (slave > 2)
            close(slave);
        execv(argv[5], argv + 5);
        _exit(127);
    }
    int status = 0, done = 0, ready = 0;
    char buffer[4096];
    while (1) {
        struct pollfd p = {.fd = master, .events = POLLIN};
        int n = poll(&p, 1, done ? 50 : 100);
        if (n > 0) {
            ssize_t got = read(master, buffer, sizeof buffer);
            if (got <= 0)
                break;
            for (ssize_t i = 0; i < got; ++i) {
                if (buffer[i] == '\x01' && !ready) {
                    ready = 1;
                    if (*input) {
                        /* PTY_PAUSE_MS: INPUT is written in pieces (split at each '|'), that long apart. */
                        const char *pause = getenv("PTY_PAUSE_MS");
                        const char *piece = input;
                        while (*piece) {
                            const char *bar = pause ? strchr(piece, '|') : NULL;
                            size_t length = bar ? (size_t)(bar - piece) : strlen(piece);
                            if (length)
                                write(master, piece, length);
                            piece += length + (bar ? 1 : 0);
                            if (bar && *piece)
                                usleep((useconds_t)atoi(pause) * 1000);
                        }
                    }
                    if (sig)
                        kill(pid, sig);
                } else if (job_mode && (buffer[i] == '\4' || buffer[i] == '\5')) {
                    stopped = 1;
                    printf(buffer[i] == '\4' ? "[stopped]\n" : "[stopped; terminal not returned]\n");
                    if (later && !tick && !after_sent) {
                        write(master, later, strlen(later));
                        after_sent = 1;
                    }
                } else if (job_mode && buffer[i] == '\2') {
                    if (stopped && later && tick && !after_sent) {
                        write(master, later, strlen(later));
                        after_sent = 1;
                    }
                } else {
                    putchar(buffer[i]);
                }
            }
        } else if (done) {
            break; /* exited, and nothing more to read */
        }
        if (!done && waitpid(pid, &status, WNOHANG) == pid)
            done = 1;
    }
    /* (macOS ends the read of the master before the command is reaped: its status is asked for here) */
    while (!done && waitpid(pid, &status, 0) < 0 && errno == EINTR) {
    }
    /* (and it revokes the slave once its session leader is gone: the master answers for it there) */
    if (tcgetattr(slave, &after) != 0)
        tcgetattr(master, &after);
    if (WIFEXITED(status))
        printf("\n--\nstatus=exit:%d\n", WEXITSTATUS(status));
    else
        printf("\n--\nstatus=signal:%d\n", WTERMSIG(status));
    if (same(&before, &after)) {
        printf("termios=same\n");
    } else {
        /* (one word, so a test that expects "same" shows what differed: flags before>after, then control characters) */
        printf("termios=changed:i=%lx>%lx,o=%lx>%lx,c=%lx>%lx,l=%lx>%lx", (unsigned long)before.c_iflag,
               (unsigned long)after.c_iflag, (unsigned long)before.c_oflag, (unsigned long)after.c_oflag,
               (unsigned long)before.c_cflag, (unsigned long)after.c_cflag, (unsigned long)before.c_lflag,
               (unsigned long)after.c_lflag);
        for (size_t i = 0; i < sizeof before.c_cc; ++i)
            if (before.c_cc[i] != after.c_cc[i])
                printf(",cc%zu=%d>%d", i, before.c_cc[i], after.c_cc[i]);
        printf("\n");
    }
    return 0;
}
