/*
 *  __________________________________
 * / luna/src/std/random/native.c     \
 * |                                  |
 * | @std.random core: xoshiro256**   |
 * | generators and the system CSPRNG |
 * |                                  |
 * | License: MPL 2.0                 |
 * |                                  |
 * \ Copyright (c) 2026 wux4an        /
 *  ----------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/int64.h"
#include "std/std.h"

#include "lauxlib.h"

#include <errno.h>
#include <math.h>
#include <stdint.h>
#include <string.h>
#include <sys/random.h>

/* The core of @std.random (internals/specs/std-random.md, @std.random.native):
 * generators and the system's CSPRNG. A generator is xoshiro256** (Blackman
 * and Vigna) seeded through SplitMix64, so a seed gives the same sequence on
 * every target; the secure generator reads getrandom(2) on every draw (no
 * buffer that a child process could inherit). The helpers (choice,
 * shuffle, weighted...) are in random.lua, on the methods table of this
 * file's metatable. */

#define GENERATOR_META "luna.random.generator"
#define TWO53 9007199254740992.0

typedef struct {
    int secure;
    uint64_t s[4];
} Generator;

static void system_bytes(lua_State *L, void *buffer, size_t n) {
    unsigned char *p = (unsigned char *)buffer;
    while (n) {
        ssize_t got = getrandom(p, n, 0);
        if (got < 0) {
            if (errno == EINTR)
                continue;
            luaL_error(L, "random: getrandom failed: %s", strerror(errno));
        }
        p += got;
        n -= (size_t)got;
    }
}

static uint64_t splitmix64(uint64_t *x) {
    uint64_t z = (*x += 0x9E3779B97F4A7C15ull);
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ull;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBull;
    return z ^ (z >> 31);
}

static uint64_t rotl(uint64_t x, int k) {
    return (x << k) | (x >> (64 - k));
}

static uint64_t next(lua_State *L, Generator *g) {
    if (g->secure) {
        uint64_t x;
        system_bytes(L, &x, sizeof x);
        return x;
    }
    uint64_t *s = g->s;
    uint64_t result = rotl(s[1] * 5, 7) * 9;
    uint64_t t = s[1] << 17;
    s[2] ^= s[0];
    s[3] ^= s[1];
    s[1] ^= s[2];
    s[0] ^= s[3];
    s[2] ^= t;
    s[3] = rotl(s[3], 45);
    return result;
}

/* Seeds from the value at `index`: nil (the system), an integer number, an
 * int64 or a string (hashed with FNV-1a 64). */
static void seed_from(lua_State *L, Generator *g, int index) {
    uint64_t seed;
    const luna_int64 *x = luna_int64_test(L, index);
    if (x) {
        seed = x->bits;
    } else {
        switch (lua_type(L, index)) {
        case LUA_TNONE:
        case LUA_TNIL:
            system_bytes(L, &seed, sizeof seed);
            break;
        case LUA_TNUMBER: {
            lua_Number n = lua_tonumber(L, index);
            if (n != floor(n) || n > TWO53 || n < -TWO53)
                luaL_error(L, "random: the seed must be an integer within 2^53 (or an int64 or a string)");
            seed = (uint64_t)(int64_t)n;
            break;
        }
        case LUA_TSTRING: {
            size_t length;
            const unsigned char *s = (const unsigned char *)lua_tolstring(L, index, &length);
            seed = 0xcbf29ce484222325ull;
            for (size_t i = 0; i < length; ++i)
                seed = (seed ^ s[i]) * 0x100000001b3ull;
            break;
        }
        default:
            luaL_error(L, "random: the seed must be a number, an int64 or a string, got %s", luaL_typename(L, index));
            return;
        }
    }
    for (int i = 0; i < 4; ++i)
        g->s[i] = splitmix64(&seed);
}

static Generator *new_generator(lua_State *L, int secure) {
    Generator *g = (Generator *)lua_newuserdata(L, sizeof *g);
    memset(g, 0, sizeof *g);
    g->secure = secure;
    luaL_getmetatable(L, GENERATOR_META);
    lua_setmetatable(L, -2);
    return g;
}

static Generator *check_generator(lua_State *L) {
    return (Generator *)luaL_checkudata(L, 1, GENERATOR_META);
}

/* core.new(seed?) */
static int random_new(lua_State *L) {
    lua_settop(L, 1); /* the seed stays at 1, nil when absent */
    Generator *g = new_generator(L, 0);
    seed_from(L, g, 1);
    return 1;
}

/* core.secure() */
static int random_secure(lua_State *L) {
    new_generator(L, 1);
    return 1;
}

static int g_seed(lua_State *L) {
    Generator *g = check_generator(L);
    if (g->secure)
        return luaL_error(L, "random.secure cannot be seeded");
    lua_settop(L, 2);
    seed_from(L, g, 2);
    lua_settop(L, 1);
    return 1;
}

static int g_float(lua_State *L) {
    Generator *g = check_generator(L);
    lua_pushnumber(L, (lua_Number)(next(L, g) >> 11) * (1.0 / TWO53));
    return 1;
}

/* A bound of int: an int64, or an integer number within 2^53. `kind` is
 * -1 for a number, else the int64's is_unsigned. */
static uint64_t bound(lua_State *L, int index, int *kind) {
    const luna_int64 *x = luna_int64_test(L, index);
    if (x) {
        *kind = x->is_unsigned;
        return x->bits;
    }
    if (lua_type(L, index) != LUA_TNUMBER)
        luaL_error(L, "random.int: number or int64 expected, got %s", luaL_typename(L, index));
    lua_Number n = lua_tonumber(L, index);
    if (n != floor(n))
        luaL_error(L, "random.int: bounds must be integers");
    if (n > TWO53 || n < -TWO53)
        luaL_error(L, "random.int: a bound beyond 2^53 must be an int64");
    *kind = -1;
    return (uint64_t)(int64_t)n;
}

/* int(a, b): uniform in [a, b] by rejection sampling (no modulo bias). */
static int g_int(lua_State *L) {
    Generator *g = check_generator(L);
    int ka, kb;
    uint64_t a = bound(L, 2, &ka), b = bound(L, 3, &kb);
    if (ka >= 0 && kb >= 0 && ka != kb)
        return luaL_error(L, "random.int: cannot mix signed and unsigned bounds");
    int kind = ka >= 0 ? ka : kb; /* -1: both numbers */
    if (kind == 1 ? a > b : (int64_t)a > (int64_t)b)
        return luaL_error(L, "random.int: empty interval");
    uint64_t span = b - a, x;
    if (span == UINT64_MAX) {
        x = next(L, g);
    } else {
        uint64_t range = span + 1, threshold = (0 - range) % range;
        do {
            x = next(L, g);
        } while (x < threshold);
        x %= range;
    }
    uint64_t result = a + x;
    if (kind < 0)
        lua_pushnumber(L, (lua_Number)(int64_t)result);
    else
        luna_int64_push(L, result, kind);
    return 1;
}

static int g_bytes(lua_State *L) {
    Generator *g = check_generator(L);
    lua_Integer n = luaL_checkinteger(L, 2);
    luaL_argcheck(L, n >= 0, 2, "count must not be negative");
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    if (g->secure) {
        while (n > 0) {
            char chunk[256];
            size_t take = n < (lua_Integer)sizeof chunk ? (size_t)n : sizeof chunk;
            system_bytes(L, chunk, take);
            luaL_addlstring(&b, chunk, take);
            n -= (lua_Integer)take;
        }
    } else {
        while (n > 0) {
            uint64_t x = next(L, g);
            for (int i = 0; i < 8 && n > 0; ++i, --n)
                luaL_addchar(&b, (char)(x >> (8 * i)));
        }
    }
    luaL_pushresult(&b);
    return 1;
}

static int g_tostring(lua_State *L) {
    lua_pushstring(L, check_generator(L)->secure ? "random.secure" : "random.generator");
    return 1;
}

int luaopen_std_random_native(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"seed", g_seed}, {"float", g_float}, {"int", g_int}, {"bytes", g_bytes}, {NULL, NULL},
    };
    static const luaL_Reg functions[] = {{"new", random_new}, {"secure", random_secure}, {NULL, NULL}};
    luaL_newmetatable(L, GENERATOR_META);
    lua_pushcfunction(L, g_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_pushvalue(L, -1);
    lua_setfield(L, -3, "__index");
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    lua_insert(L, -2);
    lua_setfield(L, -2, "methods"); /* random.lua adds the helpers here */
    lua_remove(L, -2);
    return 1;
}
