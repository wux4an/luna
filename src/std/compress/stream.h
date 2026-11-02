/*
 *  _________________________________________
 * / luna/src/std/compress/stream.h          \
 * |                                         |
 * | @std.compress core: the stream contract |
 * | its parts share                         |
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

#ifndef LUNA_STD_COMPRESS_STREAM_H
#define LUNA_STD_COMPRESS_STREAM_H

#include "std/errors.h"

#include "lauxlib.h"

#include <stdlib.h>
#include <string.h>

/* What the parts of @std.compress's core share (internals/specs/std-compress.md):
 * one stream contract for every library. Each part (zlib.c, zstd.c,
 * brotli.c) is an entry of its own (@std.compress.native.<library>), so a
 * binary carries only the libraries its formats need; this header is
 * static, so each part has its own copy and none reaches another's library.
 *
 * A stream is fed with `run(input, from, op, limit)`: it consumes what it
 * can of input[from..] and produces at most `limit` bytes (never more than
 * CHUNK), answering
 *
 *   data, next, status
 *
 * where `next` is the first byte not consumed and `status` is "input" (it
 * needs more input; everything given was consumed), "output" (call again:
 * more output is ready) or "end" (the stream ended; input from `next` on
 * is after it); or nil, message, code ("invalid"). `op` is "process",
 * "flush" (compressors: emit everything so far) or "finish" (compressors:
 * end the stream; decompressors: nothing more will come). compress.lua
 * gathers the pieces and enforces the limit on what decompression
 * produces: no C call makes more than `limit` bytes. */

#define STREAM_META "luna.compress.stream"
#define CHUNK 65536
/* The most input one call takes (compress.lua calls again with the rest):
 * zlib counts its input in 32 bits, and a larger count would wrap. */
#define INPUT_MAX ((size_t)1 << 30)

enum { OP_PROCESS, OP_FLUSH, OP_FINISH };
enum { STATUS_INPUT, STATUS_OUTPUT, STATUS_END, STATUS_FAILED };

typedef struct Stream Stream;

/* A library's step: STATUS_* (STATUS_FAILED with nil, message, code pushed). */
typedef int (*stream_step)(lua_State *L, Stream *s, const unsigned char *in, size_t length, int op, size_t limit,
                           unsigned char *out, size_t *produced, size_t *consumed);

struct Stream {
    int compress;       /* a compressor, else a decompressor */
    int ready;          /* the library's state is set up (and must be freed) */
    int failed;         /* an error: nothing more */
    int ended;          /* the stream ended (decompressors), or finish was done */
    int boundary;       /* a gzip member or a zstd frame ended; another may follow */
    int kind;           /* the part's own: which format */
    unsigned char *out; /* CHUNK bytes of output, kept for every call */
    void *state;        /* the library's */
    stream_step step;
    void (*destroy)(Stream *s);
};

static void stream_free(Stream *s) {
    free(s->out);
    s->out = NULL;
    if (s->ready) {
        s->ready = 0;
        s->destroy(s);
    }
}

static Stream *stream_check(lua_State *L) {
    Stream *s = luaL_checkudata(L, 1, STREAM_META);
    if (!s->ready)
        luaL_error(L, "compress: the stream is closed");
    return s;
}

static int stream_fail(lua_State *L, Stream *s, const char *message) {
    s->failed = 1;
    luna_std_fail(L, "compress", "invalid", "%s", message);
    return STATUS_FAILED;
}

/* stream:run(input, from, op, limit) -> data, next, status | nil, message, code */
static int stream_run(lua_State *L) {
    static const char *const ops[] = {"process", "flush", "finish", NULL};
    static const char *const statuses[] = {"input", "output", "end"};
    Stream *s = stream_check(L);
    size_t size;
    const char *input = luaL_checklstring(L, 2, &size);
    lua_Integer from = luaL_checkinteger(L, 3);
    int op = luaL_checkoption(L, 4, NULL, ops);
    lua_Integer limit = luaL_checkinteger(L, 5);
    luaL_argcheck(L, from >= 1 && (size_t)(from - 1) <= size, 3, "out of range");
    luaL_argcheck(L, limit >= 1, 5, "a positive size expected");
    if (s->failed)
        return luna_std_fail(L, "compress", "invalid", "the stream failed before");
    if (limit > CHUNK)
        limit = CHUNK;
    size_t length = size - (size_t)(from - 1);
    if (length > INPUT_MAX)
        length = INPUT_MAX;
    size_t produced = 0, consumed = 0;
    int status = s->step(L, s, (const unsigned char *)input + from - 1, length, op, (size_t)limit, s->out, &produced,
                         &consumed);
    if (status == STATUS_FAILED)
        return 3; /* nil, message, code pushed */
    if (status == STATUS_END)
        s->ended = 1;
    lua_pushlstring(L, (const char *)s->out, produced);
    lua_pushinteger(L, from + (lua_Integer)consumed);
    lua_pushstring(L, statuses[status]);
    return 3;
}

/* stream:at_end() -> whether the stream can end here (a decompressor whose
 * data ended, or is between gzip members or zstd frames). */
static int stream_at_end(lua_State *L) {
    Stream *s = stream_check(L);
    lua_pushboolean(L, s->ended || s->boundary);
    return 1;
}

static int stream_close(lua_State *L) {
    stream_free(luaL_checkudata(L, 1, STREAM_META));
    return 0;
}

static int stream_gc(lua_State *L) {
    stream_free(luaL_checkudata(L, 1, STREAM_META));
    return 0;
}

/* A new stream of `step` and `destroy`, its output buffer allocated; the
 * part sets up `state` and then `ready`. */
static Stream *stream_new(lua_State *L, int compress, stream_step step, void (*destroy)(Stream *)) {
    Stream *s = lua_newuserdata(L, sizeof *s);
    memset(s, 0, sizeof *s);
    s->compress = compress;
    s->step = step;
    s->destroy = destroy;
    if (luaL_newmetatable(L, STREAM_META)) {
        static const luaL_Reg methods[] = {
            {"run", stream_run}, {"at_end", stream_at_end}, {"close", stream_close}, {NULL, NULL}};
        lua_pushcfunction(L, stream_gc);
        lua_setfield(L, -2, "__gc");
        lua_newtable(L);
        luaL_register(L, NULL, methods);
        lua_setfield(L, -2, "__index");
    }
    lua_setmetatable(L, -2);
    s->out = malloc(CHUNK);
    if (!s->out)
        luaL_error(L, "compress: out of memory");
    return s;
}

#endif
