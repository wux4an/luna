/*
 *  ________________________________________
 * / luna/src/std/bit/native.c              \
 * |                                        |
 * | @std.bit: bitwise operations (LuaJIT's |
 * | API)                                   |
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

#include <stdint.h>

/* @std.bit (internals/specs/std-bit.md): LuaJIT's bit module, with its
 * semantics: arguments are taken modulo 2^32 (non-integers rounded to the
 * nearest, ties to even) and results are signed 32-bit numbers. */

/* LuaJIT's conversion: adding 2^52 + 2^51 puts the integer part of x,
 * rounded by the FPU (to nearest, ties to even), in the low 32 bits of the
 * double's mantissa. */
static uint32_t to_bits(lua_State *L, int index) {
    union {
        double d;
        uint64_t u;
    } v;
    /* Numbers only: numeric strings are rejected (internals/specs/std-bit.md). */
    if (lua_type(L, index) != LUA_TNUMBER)
        luaL_typerror(L, index, "number");
    v.d = lua_tonumber(L, index) + 6755399441055744.0;
    return (uint32_t)v.u;
}

static int push(lua_State *L, uint32_t x) {
    lua_pushnumber(L, (lua_Number)(int32_t)x);
    return 1;
}

static int bit_tobit(lua_State *L) {
    return push(L, to_bits(L, 1));
}

static int bit_bnot(lua_State *L) {
    return push(L, ~to_bits(L, 1));
}

static int bit_band(lua_State *L) {
    int top = lua_gettop(L);
    uint32_t x = to_bits(L, 1);
    for (int i = 2; i <= top; ++i)
        x &= to_bits(L, i);
    return push(L, x);
}

static int bit_bor(lua_State *L) {
    int top = lua_gettop(L);
    uint32_t x = to_bits(L, 1);
    for (int i = 2; i <= top; ++i)
        x |= to_bits(L, i);
    return push(L, x);
}

static int bit_bxor(lua_State *L) {
    int top = lua_gettop(L);
    uint32_t x = to_bits(L, 1);
    for (int i = 2; i <= top; ++i)
        x ^= to_bits(L, i);
    return push(L, x);
}

static int bit_lshift(lua_State *L) {
    uint32_t x = to_bits(L, 1), n = to_bits(L, 2) & 31;
    return push(L, x << n);
}

static int bit_rshift(lua_State *L) {
    uint32_t x = to_bits(L, 1), n = to_bits(L, 2) & 31;
    return push(L, x >> n);
}

static int bit_arshift(lua_State *L) {
    uint32_t x = to_bits(L, 1), n = to_bits(L, 2) & 31;
    /* Arithmetic shift without relying on implementation-defined >> of
     * negative values: fill the vacated bits with the sign bit. */
    uint32_t shifted = x >> n;
    if ((x & 0x80000000u) && n)
        shifted |= ~(0xffffffffu >> n);
    return push(L, shifted);
}

static int bit_rol(lua_State *L) {
    uint32_t x = to_bits(L, 1), n = to_bits(L, 2) & 31;
    return push(L, n ? (x << n) | (x >> (32 - n)) : x);
}

static int bit_ror(lua_State *L) {
    uint32_t x = to_bits(L, 1), n = to_bits(L, 2) & 31;
    return push(L, n ? (x >> n) | (x << (32 - n)) : x);
}

static int bit_bswap(lua_State *L) {
    uint32_t x = to_bits(L, 1);
    return push(L, (x >> 24) | ((x >> 8) & 0xff00u) | ((x << 8) & 0xff0000u) | (x << 24));
}

static int bit_tohex(lua_State *L) {
    uint32_t x = to_bits(L, 1);
    int n = lua_isnoneornil(L, 2) ? 8 : (int)(int32_t)to_bits(L, 2);
    const char *digits = "0123456789abcdef";
    if (n < 0) {
        n = -n;
        digits = "0123456789ABCDEF";
    }
    if (n > 8)
        n = 8;
    char text[8];
    for (int i = n - 1; i >= 0; --i) {
        text[i] = digits[x & 15];
        x >>= 4;
    }
    lua_pushlstring(L, text, (size_t)n);
    return 1;
}

int luaopen_std_bit(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"arshift", bit_arshift}, {"band", bit_band},   {"bnot", bit_bnot},   {"bor", bit_bor},
        {"bswap", bit_bswap},     {"bxor", bit_bxor},   {"lshift", bit_lshift}, {"rol", bit_rol},
        {"ror", bit_ror},         {"rshift", bit_rshift}, {"tobit", bit_tobit}, {"tohex", bit_tohex},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
