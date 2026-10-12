/*
 *  ___________________________________
 * / luna/src/std/compress/zlib.c      \
 * |                                   |
 * | @std.compress core: the zlib part |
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
#include "zlib.h" /* deps/zlib */

/* @std.compress.native.zlib: gzip, zlib and raw deflate over zlib, for
 * @std.compress.gzip, .zlib and .deflate (stream.h has the contract). */

enum { GZIP, ZLIB, DEFLATE };

static int window_bits(int kind) {
    return kind == GZIP ? 15 + 16 : kind == ZLIB ? 15 : -15;
}

static int zlib_step(lua_State *L, Stream *s, const unsigned char *in, size_t length, int op, size_t limit,
                unsigned char *out, size_t *produced, size_t *consumed) {
    z_stream *z = s->state;
    if (!s->compress && s->boundary && length > 0) {
        /* Another gzip member: its header must follow, or this is data after
         * the end. */
        inflateReset(z);
        s->boundary = 0;
    }
    z->next_in = (Bytef *)in;
    z->avail_in = (uInt)length; /* at most INPUT_MAX */
    z->next_out = out;
    z->avail_out = (uInt)limit;
    int flush = op == OP_FINISH ? Z_FINISH : op == OP_FLUSH ? Z_SYNC_FLUSH : Z_NO_FLUSH;
    int r = s->compress ? deflate(z, flush) : inflate(z, Z_NO_FLUSH);
    *produced = limit - z->avail_out;
    *consumed = length - z->avail_in;
    if (s->compress) {
        if (r == Z_STREAM_END)
            return STATUS_END;
        if (r != Z_OK && r != Z_BUF_ERROR)
            return stream_fail(L, s, "the compressor failed");
        return z->avail_out == 0 ? STATUS_OUTPUT : STATUS_INPUT;
    }
    if (r == Z_STREAM_END) {
        if (s->kind == GZIP) {
            s->boundary = 1; /* gzip -d reads members one after another */
            return z->avail_in == 0 ? STATUS_INPUT : STATUS_OUTPUT;
        }
        return STATUS_END;
    }
    if (r == Z_DATA_ERROR || r == Z_NEED_DICT || r == Z_STREAM_ERROR)
        return stream_fail(L, s, z->msg ? z->msg : "damaged data");
    if (r == Z_MEM_ERROR)
        return luaL_error(L, "compress: out of memory");
    return z->avail_out == 0 ? STATUS_OUTPUT : STATUS_INPUT;
}

static void zlib_destroy(Stream *s) {
    if (s->compress)
        deflateEnd(s->state);
    else
        inflateEnd(s->state);
    free(s->state);
}

/* core.stream(kind, compress, level) -> stream; kind "gzip" | "zlib" | "deflate" */
static int zlib_stream(lua_State *L) {
    static const char *const kinds[] = {"gzip", "zlib", "deflate", NULL};
    int kind = luaL_checkoption(L, 1, NULL, kinds);
    int compress = lua_toboolean(L, 2);
    int level = (int)luaL_optinteger(L, 3, 6);
    Stream *s = stream_new(L, compress, zlib_step, zlib_destroy);
    s->kind = kind;
    z_stream *z = calloc(1, sizeof *z);
    if (!z)
        return luaL_error(L, "compress: out of memory");
    int r = compress
                /* gzip's header: no name, no time (0), OS "Unix" on every
                 * target: the same bytes everywhere. */
                ? deflateInit2(z, level, Z_DEFLATED, window_bits(kind), 8, Z_DEFAULT_STRATEGY)
                : inflateInit2(z, window_bits(kind));
    if (r != Z_OK) {
        free(z);
        return luaL_error(L, "compress: %s", r == Z_MEM_ERROR ? "out of memory" : "cannot start the stream");
    }
    s->state = z;
    s->ready = 1;
    return 1;
}

static int zlib_library_version(lua_State *L) {
    lua_pushstring(L, zlibVersion());
    return 1;
}

int luaopen_std_compress_native_zlib(lua_State *L) {
    static const luaL_Reg functions[] = {{"stream", zlib_stream}, {"version", zlib_library_version}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
