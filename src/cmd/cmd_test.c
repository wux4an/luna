/*
 *  ___________________________
 * / luna/src/cmd/cmd_test.c   \
 * |                           |
 * | luna test command         |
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

#include "cmd/cmd_test.h"

#include "core/compiler.h"
#include "runtime/runtime.h"
#include "std/std.h"

/* The parent process uses luna.internal; the children (one test file
 * each) also need @std, like `luna run`. */
static void preload(lua_State *L) {
    luna_std_preload(L);
    luna_compiler_preload(L);
}

/* The pipeline is Lua (src/test/, embedded), like the `luna build` one. */
static int load_main(lua_State *L, void *unused) {
    (void)unused;
    return luna_compiler_load(L, "luna.test.main");
}

int cmd_test(int argc, const char **argv) {
    return luna_runtime_main("luna test", argc, argv, preload, load_main, NULL);
}
