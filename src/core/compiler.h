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

/* The mirror of the locked dependencies (internals/specs/dependencies.md, D34): does
 * `<root>/.luna/deps` match `<root>/Luna.lock` as luna wrote it (a stamp keyed with
 * the machine's key, entries checked by lstat)? */
int luna_mirror_valid(const char *root);

/* Writes the stamp for the mirror as it is. 0, or an errno. */
int luna_mirror_seal(const char *root);

/* Leaves on top of the stack the chunk of the embedded module `name` (e.g.
 * "luna.cmd.build"). Non-zero on failure, with the message on top. */
int luna_compiler_load(lua_State *L, const char *name);

#endif
