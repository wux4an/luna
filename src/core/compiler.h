/*
 *  ________________________________________
 * / luna/src/core/compiler.h               \
 * |                                        |
 * | luna.internal: native helpers for luna |
 * | build                                  |
 * |                                        |
 * | License: MPL 2.0                       |
 * |                                        |
 * \ Copyright (c) 2026 wux4an              /
 *  ----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#ifndef LUNA_CORE_COMPILER_H
#define LUNA_CORE_COMPILER_H

#include "lua.h"

/* Registers `luna.internal` in package.preload: native helpers for the
 * `luna build` pipeline (compile to bytecode, detect require...). Internal
 * and unstable: not part of @std and never included in binaries. */
void luna_compiler_preload(lua_State *L);

/* Leaves on top of the stack the chunk of the embedded module `name` (e.g.
 * "luna.build.main"). Non-zero on failure, with the message on top. */
int luna_compiler_load(lua_State *L, const char *name);

#endif
