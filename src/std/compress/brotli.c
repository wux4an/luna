/*
 *  _____________________________________
 * / luna/src/std/compress/brotli.c      \
 * |                                     |
 * | @std.compress core: the brotli part |
 * |                                     |
 * | License: MPL 2.0                    |
 * |                                     |
 * \ Copyright (c) 2026 wux4an           /
 *  -------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "brotli/decode.h" /* deps/brotli */
#include "brotli/encode.h"
#include "stream.h"

/* @std.compress.native.brotli: brotli, for @std.compress.brotli (stream.h
 * has the contract). */

/* A flush or a finish goes on, with the same operation, until the encoder
 * has nothing more to give. */
static int brotli_step(lua_State *L, Stream *s, const unsigned char *in, size_t length, int op, size_t limit,
                unsigned char *out, size_t *produced, size_t *consumed) {
    size_t avail_in = length, avail_out = limit;
    const uint8_t *next_in = in;
    uint8_t *next_out = out;
    if (s->compress) {
        BrotliEncoderOperation operation = op == OP_FINISH  ? BROTLI_OPERATION_FINISH
                                           : op == OP_FLUSH ? BROTLI_OPERATION_FLUSH
                                                            : BROTLI_OPERATION_PROCESS;
        int ok = BrotliEncoderCompressStream(s->state, operation, &avail_in, &next_in, &avail_out, &next_out, NULL);
        *produced = limit - avail_out;
        *consumed = length - avail_in;
        if (!ok)
            return stream_fail(L, s, "the compressor failed");
        if (op == OP_FINISH && BrotliEncoderIsFinished(s->state))
            return STATUS_END;
        if (BrotliEncoderHasMoreOutput(s->state) || avail_out == 0 || (op != OP_PROCESS && avail_in > 0))
            return STATUS_OUTPUT;
        return op == OP_FINISH ? STATUS_OUTPUT : STATUS_INPUT;
    }
    BrotliDecoderResult r = BrotliDecoderDecompressStream(s->state, &avail_in, &next_in, &avail_out, &next_out, NULL);
    *produced = limit - avail_out;
    *consumed = length - avail_in;
    if (r == BROTLI_DECODER_RESULT_ERROR)
        /* "_ERROR_FORMAT_..." without its leading underscore */
        return stream_fail(L, s, BrotliDecoderErrorString(BrotliDecoderGetErrorCode(s->state)) + 1);
    if (r == BROTLI_DECODER_RESULT_SUCCESS)
        return STATUS_END;
    return r == BROTLI_DECODER_RESULT_NEEDS_MORE_OUTPUT ? STATUS_OUTPUT : STATUS_INPUT;
}

static void brotli_destroy(Stream *s) {
    if (s->compress)
        BrotliEncoderDestroyInstance(s->state);
    else
        BrotliDecoderDestroyInstance(s->state);
}

/* core.stream(compress, level) -> stream. The default window (2^22); large
 * windows (a non-standard extension) are never accepted by the decoder. */
static int brotli_stream(lua_State *L) {
    int compress = lua_toboolean(L, 1);
    int level = (int)luaL_optinteger(L, 2, 6);
    Stream *s = stream_new(L, compress, brotli_step, brotli_destroy);
    if (compress) {
        BrotliEncoderState *e = BrotliEncoderCreateInstance(NULL, NULL, NULL);
        if (!e)
            return luaL_error(L, "compress: out of memory");
        s->state = e;
        s->ready = 1;
        if (!BrotliEncoderSetParameter(e, BROTLI_PARAM_QUALITY, (uint32_t)level))
            return luaL_error(L, "compress: cannot start the brotli stream");
    } else {
        BrotliDecoderState *d = BrotliDecoderCreateInstance(NULL, NULL, NULL);
        if (!d)
            return luaL_error(L, "compress: out of memory");
        s->state = d;
        s->ready = 1;
    }
    return 1;
}

static int brotli_library_version(lua_State *L) {
    uint32_t v = BrotliDecoderVersion();
    lua_pushfstring(L, "%d.%d.%d", (int)(v >> 24), (int)((v >> 12) & 0xfff), (int)(v & 0xfff));
    return 1;
}

int luaopen_std_compress_native_brotli(lua_State *L) {
    static const luaL_Reg functions[] = {{"stream", brotli_stream}, {"version", brotli_library_version}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
