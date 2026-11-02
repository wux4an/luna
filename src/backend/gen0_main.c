/*
 *  ______________________________
 * / luna/src/backend/gen0_main.c \
 * |                              |
 * | Gen 0 compiler entrypoint    |
 * |                              |
 * | License: MPL 2.0             |
 * |                              |
 * \ Copyright (c) 2026 wux4an    /
 *  ------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "luna_backend.h"

#include <stdio.h>

/* Gen 0 compiler: only the backend, without the Lua runtime. It is used to
 * compile the full luna (see internals/compiler.md, "Generations"). */
int main(int argc, char **argv) {
    int handled;
    int result = luna_backend_main(argc, (const char *const *)argv, &handled);
    if (handled)
        return result;
    fputs("luna (gen 0): compiler only. Usage: luna cc|c++ [clang flags]\n", stderr);
    return 1;
}
