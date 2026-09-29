/*
 *  ___________________________
 * / luna/src/cmd/cmd_init.c   \
 * |                           |
 * | luna init command         |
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

#include "cmd/cmd_init.h"

#include "core/compiler.h"
#include "runtime/runtime.h"
#include "std/std.h"

/* luna.internal and the project model, plus @std (Luna.toml is read with
 * @std.toml). */
static void preload(lua_State *L) {
    luna_std_preload(L);
    luna_compiler_preload(L);
}

/* The command is Lua (src/project/init.lua, embedded), like `luna build`. */
static int load_main(lua_State *L, void *unused) {
    (void)unused;
    return luna_compiler_load(L, "luna.project.init");
}

int cmd_init(int argc, const char **argv) {
    return luna_runtime_main("luna init", argc, argv, preload, load_main, NULL);
}
