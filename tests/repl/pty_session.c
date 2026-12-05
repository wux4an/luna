/*
 *  _________________________________________
 * / luna/tests/repl/pty_session.c           \
 * |                                         |
 * | A pty relay for the REPL's tests: types |
 * | at a program, sees its screen           |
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

#define _GNU_SOURCE
#include <errno.h>
#include <poll.h>
#include <pty.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

/* A pseudo-terminal for tests that type at a program (tests/repl/pty_test.lua): runs a command on a new
 * pty of COLS x ROWS as its controlling terminal and relays: what the helper reads on its stdin is typed
 * on the terminal, what the terminal shows is written on its stdout, byte for byte. The sequence
 * ESC ] R <cols> ; <rows> BEL on stdin is not typed: it resizes the terminal (the child gets SIGWINCH).
 * When the command ends, the helper ends with its status (128 + n for a signal) once the terminal has
 * been drained.
 *
 * PTY_SIGNAL=<n> in the environment: the helper sends the command that signal when its output first
 * turns bracketed paste on (ESC [ ? 2004 h), so a test can end the editor while it is on screen.
 *
 * usage: pty_session COLS ROWS command [args...] */

static int resize(int master, const char *spec) {
    struct winsize size;
    if (ioctl(master, TIOCGWINSZ, &size) != 0)
        return -1;
    size.ws_col = (unsigned short)atoi(spec);
    const char *semi = strchr(spec, ';');
    if (semi)
        size.ws_row = (unsigned short)atoi(semi + 1);
    return ioctl(master, TIOCSWINSZ, &size);
}

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: pty_session COLS ROWS command [args...]\n");
        return 2;
    }
    struct winsize size = {.ws_col = (unsigned short)atoi(argv[1]), .ws_row = (unsigned short)atoi(argv[2])};
    int master, slave;
    if (openpty(&master, &slave, NULL, NULL, &size) != 0) {
        perror("openpty");
        return 2;
    }
    pid_t pid = fork();
    if (pid == 0) {
        setsid();
        ioctl(slave, TIOCSCTTY, 0);
        dup2(slave, 0);
        dup2(slave, 1);
        dup2(slave, 2);
        close(master);
        if (slave > 2)
            close(slave);
        execv(argv[3], argv + 3);
        _exit(127);
    }
    close(slave);
    int status = 0, done = 0, input_open = 1;
    const char *signal_env = getenv("PTY_SIGNAL");
    int signal_after = signal_env ? atoi(signal_env) : 0;
    char buffer[4096], pending[64];
    size_t held = 0; /* an escape sequence of ours that the read cut */
    while (1) {
        struct pollfd fds[2] = {{.fd = master, .events = POLLIN}, {.fd = input_open ? 0 : -1, .events = POLLIN}};
        int n = poll(fds, 2, done ? 100 : 1000);
        if (n > 0 && (fds[0].revents & (POLLIN | POLLHUP))) {
            ssize_t got = read(master, buffer, sizeof buffer);
            if (got <= 0)
                break;
            if (signal_after && memmem(buffer, (size_t)got, "\x1b[?2004h", 8)) {
                kill(pid, signal_after);
                signal_after = 0;
            }
            ssize_t off = 0;
            while (off < got) {
                ssize_t w = write(1, buffer + off, (size_t)(got - off));
                if (w <= 0)
                    break;
                off += w;
            }
        }
        if (n > 0 && input_open && (fds[1].revents & (POLLIN | POLLHUP))) {
            char in[4096], typed[4096 + 64];
            size_t typed_n = 0; /* what this read types, written to the terminal in one piece */
            ssize_t got = read(0, in, sizeof in);
            if (got <= 0) {
                input_open = 0;
            } else {
                for (ssize_t i = 0; i < got; ++i) {
                    char c = in[i];
                    /* ESC ] R <cols> ; <rows> BEL is ours; anything that stops matching it is typed. */
                    if (held == 0 && c == '\x1b') {
                        pending[held++] = c;
                    } else if (held == 1 && c == ']') {
                        pending[held++] = c;
                    } else if (held == 2 && c == 'R') {
                        pending[held++] = c;
                    } else if (held >= 3 && c == '\a') {
                        pending[held] = 0;
                        resize(master, pending + 3);
                        held = 0;
                    } else if (held >= 3 && held < sizeof pending - 1) {
                        pending[held++] = c;
                    } else {
                        if (held > 0) {
                            memcpy(typed + typed_n, pending, held);
                            typed_n += held;
                            held = 0;
                        }
                        typed[typed_n++] = c;
                    }
                }
                /* A test sends the sequence in one write: what is still held at the end of a read is typed (a lone
                 * Escape is a key). */
                if (held > 0 && held < 3) {
                    memcpy(typed + typed_n, pending, held);
                    typed_n += held;
                    held = 0;
                }
                /* Whole chunks: an escape sequence must not reach the program a byte at a time. */
                for (size_t off = 0; off < typed_n;) {
                    ssize_t w = write(master, typed + off, typed_n - off);
                    if (w < 0 && errno == EINTR)
                        continue;
                    if (w <= 0)
                        break;
                    off += (size_t)w;
                }
            }
        }
        if (!done && waitpid(pid, &status, WNOHANG) == pid)
            done = 1;
        else if (done && n == 0)
            break;
    }
    if (!done)
        waitpid(pid, &status, 0);
    if (WIFEXITED(status))
        return WEXITSTATUS(status);
    return 128 + WTERMSIG(status);
}
