/*
 *  ___________________________
 * / luna/src/cmd/build/build.c  \
 * |                           |
 * | luna build command        |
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

#include "cmd/build/build.h"

#include "core/compiler.h"
#include "runtime/runtime.h"
#include "std/std.h"

/* luna.internal and the pipeline, plus @std (Luna.toml is read with
 * @std.toml). */
static void preload(lua_State *L) {
    luna_std_preload(L);
    luna_compiler_preload(L);
}

/* The pipeline is Lua (src/cmd/build/, embedded): this only starts it with the
 * same runtime as `luna run`, so a bug in the pipeline shows a traceback
 * and a user error shows its message with exit code 1. */
static int load_main(lua_State *L, void *unused) {
    (void)unused;
    return luna_compiler_load(L, "luna.cmd.build");
}

int cmd_build(int argc, const char **argv) {
    return luna_runtime_main("luna build", argc, argv, preload, load_main, NULL);
}
