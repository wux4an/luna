/*
 *  _______________________________
 * / luna/src/std/hash/native.c    \
 * |                               |
 * | @std.hash core: checksums and |
 * | non-cryptographic hashes      |
 * |                               |
 * | License: MPL 2.0              |
 * |                               |
 * \ Copyright (c) 2026 wux4an     /
 *  -------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/errors.h"
#include "std/int64.h"
#include "std/std.h"

#include "lauxlib.h"

#include <math.h>
#include <pthread.h>
#include <stdint.h>
#include <string.h>

/* xxHash header-only: every function is static, so modules linked side by
 * side cannot clash. */
#define XXH_INLINE_ALL
#include "deps/xxhash/xxhash.h"

/* The core of @std.hash (internals/specs/std-hash.md, @std.hash.native):
 * non-cryptographic hashes and checksums, one-shot and streaming. 32-bit
 * results are numbers, 64-bit ones unsigned int64 (std/int64.h); with
 * {hex = true}, lowercase hex of 8 or 16 digits. */

enum { CRC32, CRC32C, CRC64, ADLER32, FNV1A32, FNV1A64, MURMUR3, XXH32_, XXH64_, XXH3_ };

typedef struct {
    const char *name;
    int kind;
    int bits;   /* of the result: 32 or 64 */
    int seeded; /* takes a seed */
    uint64_t default_seed;
} Algorithm;

static const Algorithm algorithms[] = {
    {"crc32", CRC32, 32, 1, 0},     {"crc32c", CRC32C, 32, 1, 0},   {"crc64", CRC64, 64, 0, 0},
    {"adler32", ADLER32, 32, 1, 1}, {"fnv1a32", FNV1A32, 32, 0, 0}, {"fnv1a64", FNV1A64, 64, 0, 0},
    {"murmur3", MURMUR3, 32, 1, 0}, {"xxh32", XXH32_, 32, 1, 0},    {"xxh64", XXH64_, 64, 1, 0},
    {"xxh3", XXH3_, 64, 1, 0},      {NULL, 0, 0, 0, 0},
};

/* --- CRCs: reflected, table-driven, slicing-by-8 --------------------------- */

static uint32_t crc32_table[8][256], crc32c_table[8][256];
static uint64_t crc64_table[256];

static void crc32_tables(uint32_t t[8][256], uint32_t poly) {
    for (uint32_t i = 0; i < 256; ++i) {
        uint32_t c = i;
        for (int k = 0; k < 8; ++k)
            c = c & 1 ? (c >> 1) ^ poly : c >> 1;
        t[0][i] = c;
    }
    for (int k = 1; k < 8; ++k)
        for (int i = 0; i < 256; ++i)
            t[k][i] = (t[k - 1][i] >> 8) ^ t[0][t[k - 1][i] & 0xff];
}

static void fill_tables(void) {
    crc32_tables(crc32_table, 0xedb88320u);
    crc32_tables(crc32c_table, 0x82f63b78u);
    for (uint64_t i = 0; i < 256; ++i) {
        uint64_t c = i;
        for (int k = 0; k < 8; ++k)
            c = c & 1 ? (c >> 1) ^ 0xc96c5795d7870f42ull : c >> 1;
        crc64_table[i] = c;
    }
}

/* Once per process, also with threads (async.thread). */
static void init_tables(void) {
    static pthread_once_t once = PTHREAD_ONCE_INIT;
    pthread_once(&once, fill_tables);
}

/* Bytes are read one by one, so the result does not depend on the
 * machine's endianness. */
static uint32_t crc32_update(uint32_t t[8][256], uint32_t crc, const unsigned char *p, size_t n) {
    while (n >= 8) {
        uint32_t a = crc ^ ((uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24);
        uint32_t b = (uint32_t)p[4] | (uint32_t)p[5] << 8 | (uint32_t)p[6] << 16 | (uint32_t)p[7] << 24;
        crc = t[7][a & 0xff] ^ t[6][(a >> 8) & 0xff] ^ t[5][(a >> 16) & 0xff] ^ t[4][a >> 24] ^ t[3][b & 0xff] ^
              t[2][(b >> 8) & 0xff] ^ t[1][(b >> 16) & 0xff] ^ t[0][b >> 24];
        p += 8;
        n -= 8;
    }
    while (n--)
        crc = t[0][(crc ^ *p++) & 0xff] ^ (crc >> 8);
    return crc;
}

static uint64_t crc64_update(uint64_t crc, const unsigned char *p, size_t n) {
    while (n--)
        crc = crc64_table[(crc ^ *p++) & 0xff] ^ (crc >> 8);
    return crc;
}

static uint32_t adler32_update(uint32_t adler, const unsigned char *p, size_t n) {
    uint32_t a = adler & 0xffff, b = adler >> 16;
    while (n) {
        size_t k = n < 5552 ? n : 5552; /* the most bytes before b can overflow */
        n -= k;
        while (k--) {
            a += *p++;
            b += a;
        }
        a %= 65521;
        b %= 65521;
    }
    return b << 16 | a;
}

/* --- MurmurHash3 x86_32, streaming ----------------------------------------- */

typedef struct {
    uint32_t h, tail, total;
    int tail_length;
} Murmur;

static uint32_t rotl32(uint32_t x, int r) {
    return (x << r) | (x >> (32 - r));
}

static uint32_t murmur_k(uint32_t k) {
    k *= 0xcc9e2d51u;
    k = rotl32(k, 15);
    return k * 0x1b873593u;
}

static void murmur_update(Murmur *m, const unsigned char *p, size_t n) {
    m->total += (uint32_t)n;
    for (size_t i = 0; i < n; ++i) {
        m->tail |= (uint32_t)p[i] << (8 * m->tail_length);
        if (++m->tail_length == 4) {
            m->h ^= murmur_k(m->tail);
            m->h = rotl32(m->h, 13) * 5 + 0xe6546b64u;
            m->tail = 0;
            m->tail_length = 0;
        }
    }
}

static uint32_t murmur_digest(const Murmur *m) {
    uint32_t h = m->h;
    if (m->tail_length)
        h ^= murmur_k(m->tail);
    h ^= m->total;
    h ^= h >> 16;
    h *= 0x85ebca6bu;
    h ^= h >> 13;
    h *= 0xc2b2ae35u;
    h ^= h >> 16;
    return h;
}

/* --- one state for every algorithm ----------------------------------------- */

typedef struct {
    int kind;
    union {
        uint32_t u32;
        uint64_t u64;
        Murmur murmur;
        XXH32_state_t xxh32;
        XXH64_state_t xxh64;
        XXH3_state_t *xxh3; /* 64-byte aligned: allocated by xxHash */
    } s;
} State;

static void state_init(lua_State *L, State *st, int kind, uint64_t seed) {
    st->kind = kind;
    switch (kind) {
    case CRC32:
    case CRC32C: st->s.u32 = ~(uint32_t)seed; break;
    case CRC64: st->s.u64 = ~(uint64_t)0; break;
    case ADLER32: st->s.u32 = (uint32_t)seed; break;
    case FNV1A32: st->s.u32 = 0x811c9dc5u; break;
    case FNV1A64: st->s.u64 = 0xcbf29ce484222325ull; break;
    case MURMUR3: memset(&st->s.murmur, 0, sizeof st->s.murmur); st->s.murmur.h = (uint32_t)seed; break;
    case XXH32_: XXH32_reset(&st->s.xxh32, (XXH32_hash_t)seed); break;
    case XXH64_: XXH64_reset(&st->s.xxh64, (XXH64_hash_t)seed); break;
    case XXH3_:
        st->s.xxh3 = XXH3_createState();
        if (!st->s.xxh3)
            luaL_error(L, "hash: out of memory");
        XXH3_64bits_reset_withSeed(st->s.xxh3, (XXH64_hash_t)seed);
        break;
    }
}

static void state_update(State *st, const unsigned char *p, size_t n) {
    switch (st->kind) {
    case CRC32: st->s.u32 = crc32_update(crc32_table, st->s.u32, p, n); break;
    case CRC32C: st->s.u32 = crc32_update(crc32c_table, st->s.u32, p, n); break;
    case CRC64: st->s.u64 = crc64_update(st->s.u64, p, n); break;
    case ADLER32: st->s.u32 = adler32_update(st->s.u32, p, n); break;
    case FNV1A32:
        for (size_t i = 0; i < n; ++i)
            st->s.u32 = (st->s.u32 ^ p[i]) * 16777619u;
        break;
    case FNV1A64:
        for (size_t i = 0; i < n; ++i)
            st->s.u64 = (st->s.u64 ^ p[i]) * 0x100000001b3ull;
        break;
    case MURMUR3: murmur_update(&st->s.murmur, p, n); break;
    case XXH32_: XXH32_update(&st->s.xxh32, p, n); break;
    case XXH64_: XXH64_update(&st->s.xxh64, p, n); break;
    case XXH3_: XXH3_64bits_update(st->s.xxh3, p, n); break;
    }
}

/* The result so far; the state stays usable. */
static uint64_t state_digest(const State *st) {
    switch (st->kind) {
    case CRC32:
    case CRC32C: return ~st->s.u32;
    case CRC64: return ~st->s.u64;
    case ADLER32:
    case FNV1A32: return st->s.u32;
    case FNV1A64: return st->s.u64;
    case MURMUR3: return murmur_digest(&st->s.murmur);
    case XXH32_: return XXH32_digest(&st->s.xxh32);
    case XXH64_: return XXH64_digest(&st->s.xxh64);
    case XXH3_: return XXH3_64bits_digest(st->s.xxh3);
    }
    return 0;
}

/* --- arguments and results ------------------------------------------------- */

static const char *check_string(lua_State *L, int index, size_t *length) {
    if (lua_type(L, index) != LUA_TSTRING)
        luaL_typerror(L, index, "string");
    return lua_tolstring(L, index, length);
}

/* The seed at `index` (a number or an int64 within the algorithm's width),
 * or the default when it is nil. */
static uint64_t check_seed(lua_State *L, int index, const Algorithm *a) {
    if (lua_isnoneornil(L, index))
        return a->default_seed;
    if (!a->seeded)
        luaL_error(L, "hash.%s takes no seed", a->name);
    uint64_t seed;
    int ok;
    const luna_int64 *x = luna_int64_test(L, index);
    if (x) {
        seed = x->bits;
        ok = a->bits == 64 || (!(x->bits >> 63 && !x->is_unsigned) && seed <= UINT32_MAX);
    } else if (lua_type(L, index) == LUA_TNUMBER) {
        lua_Number n = lua_tonumber(L, index);
        ok = n == floor(n) && n >= 0 && n <= (a->bits == 32 ? 4294967295.0 : 9007199254740992.0);
        seed = ok ? (uint64_t)n : 0;
    } else {
        return (uint64_t)luaL_error(L, "hash.%s: the seed must be a number or an int64, got %s", a->name,
                                    luaL_typename(L, index));
    }
    if (!ok)
        luaL_error(L, "hash.%s: the seed must be an integer in 0..2^%d-1", a->name, a->bits == 32 ? 32 : 64);
    return seed;
}

/* opts at `index`: nil or {hex = boolean}. Returns whether hex. */
static int check_hex(lua_State *L, int index, const char *name) {
    if (lua_isnoneornil(L, index))
        return 0;
    luaL_checktype(L, index, LUA_TTABLE);
    lua_pushnil(L);
    while (lua_next(L, index)) {
        lua_pop(L, 1);
        if (lua_type(L, -1) != LUA_TSTRING || strcmp(lua_tostring(L, -1), "hex") != 0) {
            lua_pushfstring(L, "hash.%s: unknown option '%s'", name,
                            lua_type(L, -1) == LUA_TSTRING ? lua_tostring(L, -1) : luaL_typename(L, -1));
            lua_error(L);
        }
    }
    lua_getfield(L, index, "hex");
    int hex = lua_toboolean(L, -1);
    lua_pop(L, 1);
    return hex;
}

static int push_result(lua_State *L, uint64_t value, int bits, int hex) {
    if (hex) {
        char text[16];
        int digits = bits / 4;
        for (int i = digits - 1; i >= 0; --i) {
            text[i] = "0123456789abcdef"[value & 15];
            value >>= 4;
        }
        lua_pushlstring(L, text, (size_t)digits);
    } else if (bits == 32) {
        lua_pushnumber(L, (lua_Number)(uint32_t)value);
    } else {
        luna_int64_push(L, value, 1);
    }
    return 1;
}

/* hash.<name>(data, seed?, opts?): `opts` may take the place of `seed`. */
static int hash_oneshot(lua_State *L) {
    const Algorithm *a = (const Algorithm *)lua_touserdata(L, lua_upvalueindex(1));
    size_t n;
    const unsigned char *p = (const unsigned char *)check_string(L, 1, &n);
    int opts = lua_istable(L, 2) ? 2 : 3;
    uint64_t seed = opts == 2 ? a->default_seed : check_seed(L, 2, a);
    int hex = check_hex(L, opts, a->name);
    uint64_t value;
    switch (a->kind) {
    case XXH32_: value = XXH32(p, n, (XXH32_hash_t)seed); break;
    case XXH64_: value = XXH64(p, n, (XXH64_hash_t)seed); break;
    case XXH3_: value = XXH3_64bits_withSeed(p, n, (XXH64_hash_t)seed); break;
    default: {
        State st;
        state_init(L, &st, a->kind, seed);
        state_update(&st, p, n);
        value = state_digest(&st);
    }
    }
    return push_result(L, value, a->bits, hex);
}

/* --- streams --------------------------------------------------------------- */

#define STREAM_META "luna.hash.stream"

typedef struct {
    const Algorithm *algorithm;
    State state;
} Stream;

static Stream *check_stream(lua_State *L) {
    return (Stream *)luaL_checkudata(L, 1, STREAM_META);
}

static int stream_gc(lua_State *L) {
    Stream *s = check_stream(L);
    if (s->state.kind == XXH3_ && s->state.s.xxh3) {
        XXH3_freeState(s->state.s.xxh3);
        s->state.s.xxh3 = NULL;
    }
    return 0;
}

static int stream_update(lua_State *L) {
    Stream *s = check_stream(L);
    size_t n;
    const unsigned char *p = (const unsigned char *)check_string(L, 2, &n);
    state_update(&s->state, p, n);
    lua_settop(L, 1);
    return 1;
}

static int stream_digest(lua_State *L) {
    Stream *s = check_stream(L);
    int hex = check_hex(L, 2, s->algorithm->name);
    return push_result(L, state_digest(&s->state), s->algorithm->bits, hex);
}

static int stream_tostring(lua_State *L) {
    lua_pushfstring(L, "hash.%s_stream", check_stream(L)->algorithm->name);
    return 1;
}

/* hash.<name>_stream(seed?) */
static int hash_stream(lua_State *L) {
    const Algorithm *a = (const Algorithm *)lua_touserdata(L, lua_upvalueindex(1));
    uint64_t seed = check_seed(L, 1, a);
    Stream *s = (Stream *)lua_newuserdata(L, sizeof *s);
    s->algorithm = a;
    s->state.kind = -1; /* nothing to free until initialized */
    luaL_getmetatable(L, STREAM_META);
    lua_setmetatable(L, -2);
    state_init(L, &s->state, a->kind, seed);
    return 1;
}

int luaopen_std_hash_native(lua_State *L) {
    static const luaL_Reg methods[] = {{"update", stream_update}, {"digest", stream_digest}, {NULL, NULL}};
    init_tables();
    luaL_newmetatable(L, STREAM_META);
    lua_pushcfunction(L, stream_gc);
    lua_setfield(L, -2, "__gc");
    lua_pushcfunction(L, stream_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);

    lua_newtable(L);
    for (const Algorithm *a = algorithms; a->name; ++a) {
        lua_pushlightuserdata(L, (void *)a);
        lua_pushcclosure(L, hash_oneshot, 1);
        lua_setfield(L, -2, a->name);
        lua_pushlightuserdata(L, (void *)a);
        lua_pushcclosure(L, hash_stream, 1);
        lua_pushfstring(L, "%s_stream", a->name);
        lua_insert(L, -2);
        lua_settable(L, -3);
    }
    return 1;
}
