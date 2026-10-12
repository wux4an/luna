/*
 *  ________________________________________
 * / luna/src/std/compress/native.c         \
 * |                                        |
 * | @std.compress core: streams over zlib, |
 * | brotli and zstd                        |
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

#include "std/std.h"

#include "lauxlib.h"

#include "brotli/decode.h" /* deps/brotli */
#include "brotli/encode.h"
#include "zlib.h" /* deps/zlib */
#include "zstd.h" /* deps/zstd */

/* The core of @std.compress (docs/specs/std-compress.md,
 * @std.compress.native): streams over zlib, brotli and zstd. */

static void push_brotli_version(lua_State *L, uint32_t v) {
    lua_pushfstring(L, "%d.%d.%d", (int)(v >> 24), (int)((v >> 12) & 0xfff), (int)(v & 0xfff));
}

/* core.versions() -> {zlib, brotli, zstd} */
static int c_versions(lua_State *L) {
    lua_createtable(L, 0, 3);
    lua_pushstring(L, zlibVersion());
    lua_setfield(L, -2, "zlib");
    push_brotli_version(L, BrotliDecoderVersion());
    lua_setfield(L, -2, "brotli");
    lua_pushstring(L, ZSTD_versionString());
    lua_setfield(L, -2, "zstd");
    return 1;
}

int luaopen_std_compress_native(lua_State *L) {
    static const luaL_Reg functions[] = {{"versions", c_versions}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
