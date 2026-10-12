/*
 *  ___________________________________
 * / luna/src/std/compress/zstd.c      \
 * |                                   |
 * | @std.compress core: the zstd part |
 * |                                   |
 * | License: MPL 2.0                  |
 * |                                   |
 * \ Copyright (c) 2026 wux4an         /
 *  -----------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "stream.h"
#include "zstd.h" /* deps/zstd */

/* @std.compress.native.zstd: Zstandard, for @std.compress.zstd (stream.h
 * has the contract). */

/* A decoder reads frames one after another, as zstd -d does: the stream may
 * end after any complete frame. */
static int zstd_step(lua_State *L, Stream *s, const unsigned char *in, size_t length, int op, size_t limit,
                unsigned char *out, size_t *produced, size_t *consumed) {
    ZSTD_inBuffer input = {in, length, 0};
    ZSTD_outBuffer output = {out, limit, 0};
    size_t r;
    if (s->compress) {
        ZSTD_EndDirective mode = op == OP_FINISH ? ZSTD_e_end : op == OP_FLUSH ? ZSTD_e_flush : ZSTD_e_continue;
        r = ZSTD_compressStream2(s->state, &output, &input, mode);
    } else {
        r = ZSTD_decompressStream(s->state, &output, &input);
    }
    *produced = output.pos;
    *consumed = input.pos;
    if (ZSTD_isError(r))
        return stream_fail(L, s, ZSTD_getErrorName(r));
    if (s->compress) {
        if (op == OP_FINISH && r == 0)
            return STATUS_END; /* the frame is complete */
        if (op != OP_PROCESS && r != 0)
            return STATUS_OUTPUT; /* more to flush */
        return output.pos == output.size ? STATUS_OUTPUT : STATUS_INPUT;
    }
    if (input.pos > 0 || output.pos > 0)
        s->boundary = r == 0; /* at the end of a frame */
    return output.pos == output.size || (r == 0 && input.pos < input.size) ? STATUS_OUTPUT : STATUS_INPUT;
}

static void zstd_destroy(Stream *s) {
    if (s->compress)
        ZSTD_freeCCtx(s->state);
    else
        ZSTD_freeDCtx(s->state);
}

/* core.stream(compress, level) -> stream. A content checksum, as the zstd
 * tool writes; a decoder's window at most 2^27 (128 MiB, Zstandard's
 * default limit), so a frame cannot demand more memory than that. */
static int zstd_stream(lua_State *L) {
    int compress = lua_toboolean(L, 1);
    int level = (int)luaL_optinteger(L, 2, 3);
    Stream *s = stream_new(L, compress, zstd_step, zstd_destroy);
    int bad;
    if (compress) {
        ZSTD_CCtx *c = ZSTD_createCCtx();
        s->state = c;
        bad = !c || ZSTD_isError(ZSTD_CCtx_setParameter(c, ZSTD_c_compressionLevel, level)) ||
              ZSTD_isError(ZSTD_CCtx_setParameter(c, ZSTD_c_checksumFlag, 1));
    } else {
        ZSTD_DCtx *d = ZSTD_createDCtx();
        s->state = d;
        bad = !d || ZSTD_isError(ZSTD_DCtx_setParameter(d, ZSTD_d_windowLogMax, 27));
    }
    s->ready = 1; /* freeing NULL contexts is allowed */
    if (bad)
        return luaL_error(L, "compress: cannot start the zstd stream");
    return 1;
}

static int zstd_library_version(lua_State *L) {
    lua_pushstring(L, ZSTD_versionString());
    return 1;
}

int luaopen_std_compress_native_zstd(lua_State *L) {
    static const luaL_Reg functions[] = {{"stream", zstd_stream}, {"version", zstd_library_version}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
