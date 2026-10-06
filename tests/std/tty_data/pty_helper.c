/* tests/std/tty_test.lua's helper: runs a command on a new pseudo-terminal
 * of COLS x ROWS as its controlling terminal. When the command writes the
 * byte 0x01 (it is ready), the helper writes INPUT to the terminal and,
 * unless SIGNAL is 0, sends it that signal. Prints what the command wrote
 * (without 0x01), then "\n--\nstatus=exit:N|signal:N\ntermios=same|changed\n":
 * whether the terminal's settings after the command equal those before.
 *
 * usage: pty_helper COLS ROWS INPUT SIGNAL command [args...] */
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
    struct termios before, after;
    tcgetattr(slave, &before);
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
                    if (*input)
                        write(master, input, strlen(input));
                    if (sig)
                        kill(pid, sig);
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
    tcgetattr(slave, &after);
    if (WIFEXITED(status))
        printf("\n--\nstatus=exit:%d\n", WEXITSTATUS(status));
    else
        printf("\n--\nstatus=signal:%d\n", WTERMSIG(status));
    printf("termios=%s\n", same(&before, &after) ? "same" : "changed");
    return 0;
}
