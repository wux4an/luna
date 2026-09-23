/*
 *  ____________________________
 * / luna/src/runtime/runtime.h \
 * |                            |
 * | Shared runtime entry       |
 * |                            |
 * | License: MPL 2.0           |
 * |                            |
 * \ Copyright (c) 2026 wux4an  /
 *  ----------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_RUNTIME_H
#define LUNA_RUNTIME_H

#include "lua.h"

/* Common entry of `luna run` and of `luna build` binaries: same state,
 * same `arg` table, same traceback and same exit code. It is also
 * compiled per target from lib/luna/runtime/, so it depends on nothing
 * outside Lua. */

/* Registers modules in package.preload (e.g. @std in `luna run`). */
typedef void (*luna_preload_fn)(lua_State *L);

/* Leaves the main chunk on top of the stack. Non-zero on failure, with the
 * error message on top. */
typedef int (*luna_load_fn)(lua_State *L, void *data);

/* Creates the state, opens the standard libs, applies `preload`, builds
 * `arg` (arg[0] = argv[0], arg[i] = argv[i]), loads the chunk with `load`
 * and runs it with argv[1..] as `...`. Errors are printed to stderr as
 * "<progname>: <message>" with a traceback. Returns the exit code. */
int luna_runtime_main(const char *progname, int argc, const char **argv,
                      luna_preload_fn preload, luna_load_fn load, void *data);

#endif
