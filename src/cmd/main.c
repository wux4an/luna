/*
 *  ___________________________
 * / luna/src/cmd/main.c           \
 * |                           |
 * | Luna entrypoint           |
 * |                           |
 * | License: MPL 2.0          |
 * |                           |
 * \ Copyright (c) 2026 wux4an /
 *  ---------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include <stdio.h>
#include <string.h>

#include "luna_backend.h"
#include "cmd/build/build.h"
#include "cmd/init/init.h"
#include "cmd/run/run.h"
#include "cmd/test/test.h"

#define LUNA_VERSION "0.1.0"

/* Like zig -h: first what Luna is, then the drop-in tools, which accept
 * the arguments of their LLVM/binutils counterparts. The drop-in list must
 * match the backend's (src/backend/tools.cpp, plus cc/c++):
 * tests/compiler/tools.sh checks it. */
static const char help[] =
    "Usage: luna <command> [arguments]\n"
    "\n"
    "Commands:\n"
    "\n"
    "  run          Run a Lua script, or the project's entry (--watch: rerun on changes)\n"
    "  build        Compile a Lua program, or the project, into static executables\n"
    "  test         Run the tests (@std.test)\n"
    "  init         Create a project (Luna.toml, src/, tests/)\n"
    "  help         Show this help (also -h, --help)\n"
    "  version      Show the version (also -V, --version)\n"
    "\n"
    "Drop-in tools (same arguments as their LLVM/binutils counterparts):\n"
    "\n"
    "  cc           C compiler (full Clang driver)\n"
    "  c++          C++ compiler\n"
    "  ar           Create and modify static libraries\n"
    "  ranlib       Generate the index of a static library\n"
    "  objcopy      Copy and transform object files\n"
    "  strip        Remove symbols and debug information\n"
    "  nm           List the symbols of an object file\n"
    "  readelf      Display the structure of an ELF file\n"
    "\n"
    "The drop-in tools also answer to their own name: with a symlink\n"
    "`cc -> luna`, `cc hello.c` is the same as `luna cc hello.c`.\n";

static int is(const char *arg, const char *a, const char *b, const char *c)
{
    return strcmp(arg, a) == 0 || strcmp(arg, b) == 0 || strcmp(arg, c) == 0;
}

int main(int argc, const char **argv)
{
    /* The compiler and the tools go first: their flags are LLVM's, not
     * luna's, and the internal jobs also invoke them (-cc1,
     * ld.lld). */
    int handled;
    int result = luna_backend_main(argc, argv, &handled);
    if (handled)
        return result;

    if (argc < 2) {
        fputs(help, stderr);
        return 1;
    }
    const char *command = argv[1];
    if (is(command, "help", "-h", "--help")) {
        fputs(help, stdout);
        return 0;
    }
    if (is(command, "version", "-V", "--version")) {
        printf("luna %s (backend API %u)\n", LUNA_VERSION, luna_backend_api_version());
        return 0;
    }
    if (strcmp(command, "run") == 0)
        return cmd_run(argc - 2, argv + 2);
    if (strcmp(command, "build") == 0)
        return cmd_build(argc - 1, argv + 1);
    if (strcmp(command, "test") == 0)
        return cmd_test(argc - 1, argv + 1);
    if (strcmp(command, "init") == 0)
        return cmd_init(argc - 1, argv + 1);

    fprintf(stderr, "luna: unknown command: %s\n"
                    "Run `luna help` to see the commands.\n", command);
    return 1;
}
