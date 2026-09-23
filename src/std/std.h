/*
 *  ___________________________
 * / luna/src/std/std.h        \
 * |                           |
 * | @std module registry      |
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

#ifndef LUNA_STD_H
#define LUNA_STD_H

#include "lua.h"

/* Registers the `@std.*` modules in package.preload: they load with
 * require("@std.<name>") and are compiled into the binary. */
void luna_std_preload(lua_State *L);

#endif
