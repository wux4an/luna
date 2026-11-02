/*
 *  ___________________________________
 * / luna/src/std/int64.h              \
 * |                                   |
 * | @std.int64 C API shared by native |
 * | modules                           |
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

#ifndef LUNA_STD_INT64_H
#define LUNA_STD_INT64_H

/* The C API of @std.int64 (internals/specs/std-int64.md), for every native module
 * that takes or returns 64-bit integers (bytes, hash, random, json...).
 *
 * Header-only, like errors.h: each module gets its own static copy and no
 * module links against another. The state they share lives in the
 * registry: the metatable (LUNA_INT64_META) and the intern cache
 * (LUNA_INT64_CACHE), both created by @std.int64. A module that pushes
 * values must have @std.int64 loaded: luna_int64_push requires it when the
 * metatable is missing, and in `luna build` the module's Lua part (or the
 * program) requires "@std.int64" so that it is linked. */

#include "lauxlib.h"
#include "lua.h"

#include <stdint.h>
#include <string.h>

#define LUNA_INT64_META "luna.int64"
#define LUNA_INT64_CACHE "luna.int64.cache"

typedef struct {
    uint64_t bits;    /* the value, two's complement when signed */
    int is_unsigned;  /* the kind */
} luna_int64;

/* The int64 at `index`, or NULL if the value is not one. */
static inline const luna_int64 *luna_int64_test(lua_State *L, int index) {
    const luna_int64 *x = (const luna_int64 *)lua_touserdata(L, index);
    if (!x || !lua_getmetatable(L, index))
        return NULL;
    lua_getfield(L, LUA_REGISTRYINDEX, LUNA_INT64_META);
    int same = lua_rawequal(L, -1, -2);
    lua_pop(L, 2);
    return same ? x : NULL;
}

/* Writes the value in `base` (2..36, lowercase) to `out`, which holds
 * LUNA_INT64_DIGITS bytes, without a terminator. Returns the length. */
#define LUNA_INT64_DIGITS 65
static inline size_t luna_int64_format(char *out, uint64_t bits, int is_unsigned, int base) {
    int negative = !is_unsigned && (bits >> 63);
    uint64_t magnitude = negative ? 0 - bits : bits;
    char reversed[LUNA_INT64_DIGITS];
    size_t n = 0;
    do {
        reversed[n++] = "0123456789abcdefghijklmnopqrstuvwxyz"[magnitude % (unsigned)base];
        magnitude /= (unsigned)base;
    } while (magnitude);
    size_t length = 0;
    if (negative)
        out[length++] = '-';
    while (n)
        out[length++] = reversed[--n];
    return length;
}

/* Pushes the int64 (bits, kind). Values are interned: equal values of a
 * kind are one userdata, so `==` and table keys behave like numbers. */
static inline void luna_int64_push(lua_State *L, uint64_t bits, int is_unsigned) {
    lua_getfield(L, LUA_REGISTRYINDEX, LUNA_INT64_CACHE);
    if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        lua_getglobal(L, "require");
        lua_pushliteral(L, "@std.int64");
        lua_call(L, 1, 0);
        lua_getfield(L, LUA_REGISTRYINDEX, LUNA_INT64_CACHE);
        if (lua_isnil(L, -1))
            luaL_error(L, "@std.int64 is not loaded");
    }
    unsigned char key[9];
    for (int i = 0; i < 8; ++i)
        key[i] = (unsigned char)(bits >> (8 * i));
    key[8] = (unsigned char)(is_unsigned != 0);
    lua_pushlstring(L, (const char *)key, sizeof key);
    lua_pushvalue(L, -1);
    lua_rawget(L, -3);
    if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        luna_int64 *x = (luna_int64 *)lua_newuserdata(L, sizeof *x);
        x->bits = bits;
        x->is_unsigned = is_unsigned != 0;
        lua_getfield(L, LUA_REGISTRYINDEX, LUNA_INT64_META);
        lua_setmetatable(L, -2);
        lua_pushvalue(L, -2); /* key */
        lua_pushvalue(L, -2); /* value */
        lua_rawset(L, -5);
    }
    lua_replace(L, -3); /* the value where the cache was */
    lua_pop(L, 1);      /* the key */
}

#endif
