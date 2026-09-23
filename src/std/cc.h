/*
 *  ________________________________
 * / luna/src/std/cc.h              \
 * |                                |
 * | @std.cc: the compiler from Lua |
 * |                                |
 * | License: MPL 2.0               |
 * |                                |
 * \ Copyright (c) 2026 wux4an      /
 *  --------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_STD_CC_H
#define LUNA_STD_CC_H

#include "lua.h"

/* `@std.cc` module: luna's C/C++ compiler from Lua. */
int luaopen_std_cc(lua_State *L);

#endif
