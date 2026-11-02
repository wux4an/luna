/*
 *  _________________________________________
 * / luna/src/std/compress/native.c          \
 * |                                         |
 * | @std.compress core: the module's native |
 * | entry                                   |
 * |                                         |
 * | License: MPL 2.0                        |
 * |                                         |
 * \ Copyright (c) 2026 wux4an               /
 *  -----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "lauxlib.h"

/* The core of @std.compress (internals/specs/std-compress.md): its parts do the
 * work, one per library (zlib.c, zstd.c, brotli.c: @std.compress.native.
 * <library>), so a binary carries only the libraries its formats require.
 * The core itself holds nothing; it is the module's native entry. */

int luaopen_std_compress_native(lua_State *L) {
    lua_newtable(L);
    return 1;
}
