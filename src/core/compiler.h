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

#endif
