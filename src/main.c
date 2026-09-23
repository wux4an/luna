/*
 *  ___________________________
 * / luna/src/main.c           \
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

#include "argparse.h"
#include "luna_backend.h"
#include "cmd/cmd_build.h"
#include "cmd/cmd_run.h"

#define LUNA_VERSION "0.1.0"

static const char *const usages[] = {
    "luna [options] <command> [arguments]",
    NULL,
};

static const char commands[] =
    "\nCommands:\n"
    "    run <script.lua>      Run a Lua script\n"
    "    build <input.lua>     Compile a Lua program into a static executable\n"
    "    cc, c++ [flags]       Compile C/C++ (full Clang driver)\n";

int main(int argc, const char **argv)
{
    /* The compiler goes first: its flags are Clang's, not luna's,
     * and the internal jobs (-cc1, ld.lld) also invoke it. */
    int handled;
    int result = luna_backend_main(argc, argv, &handled);
    if (handled)
        return result;

    int version = 0;
    struct argparse_option options[] = {
        OPT_HELP(),
        OPT_BOOLEAN('V', "version", &version, "Show the version", NULL, 0, 0),
        OPT_END(),
    };

    struct argparse argparse;
    argparse_init(&argparse, options, usages, ARGPARSE_STOP_AT_NON_OPTION);
    argparse_describe(&argparse, NULL, commands);
    argc = argparse_parse(&argparse, argc, argv);

    if (version) {
        printf("luna %s (backend API %u)\n", LUNA_VERSION, luna_backend_api_version());
        return 0;
    }
    if (argc < 1) {
        argparse_usage(&argparse);
        return 1;
    }
    if (strcmp(argv[0], "run") == 0)
        return cmd_run(argc - 1, argv + 1);
    if (strcmp(argv[0], "build") == 0)
        return cmd_build(argc, argv);

    fprintf(stderr, "luna: unknown command: %s\n\n", argv[0]);
    argparse_usage(&argparse);
    return 1;
}
