/*
 *  ___________________________________
 * / luna/src/std/int64/native.c       \
 * |                                   |
 * | @std.int64: exact 64-bit integers |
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

#include "std/errors.h"
#include "std/int64.h"
#include "std/std.h"

#include "lauxlib.h"

#include <math.h>
#include <stdarg.h>
#include <stdint.h>

/* @std.int64 (internals/specs/std-int64.md): interned userdata holding 64 bits
 * and a kind (signed or unsigned). The userdata layout, the intern cache and
 * the push/test functions are shared with other modules through
 * std/int64.h; this file adds the metatable, the operators and the
 * methods. Arithmetic is done on uint64_t, so overflow wraps without
 * undefined behavior. */

#define TWO53 9007199254740992.0
#define TWO63 9223372036854775808.0
#define TWO64 18446744073709551616.0

enum { NUMBER = -1, SIGNED = 0, UNSIGNED = 1 };

typedef struct {
    uint64_t bits;
    int kind; /* NUMBER, SIGNED or UNSIGNED */
} Operand;

/* Raises with the position of the Lua code that called the operator or
 * method (luaL_error would point at this C function, which has none). */
static int raise(lua_State *L, const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    luaL_where(L, 2);
    lua_pushvfstring(L, fmt, args);
    va_end(args);
    lua_concat(L, 2);
    return lua_error(L);
}

/* The exact bits of an integer number within ±2^53, or why it is not one. */
static const char *number_bits(lua_Number n, uint64_t *bits) {
    if (n != n || n != floor(n))
        return "is not an integer";
    if (n > TWO53 || n < -TWO53)
        return "is beyond 2^53 (use a string)";
    *bits = (uint64_t)(int64_t)n;
    return NULL;
}

/* An operand of an operator or method: an int64 or an integer number. */
static Operand operand(lua_State *L, int index) {
    Operand o = {0, NUMBER};
    const luna_int64 *x = luna_int64_test(L, index);
    if (x) {
        o.bits = x->bits;
        o.kind = x->is_unsigned ? UNSIGNED : SIGNED;
    } else if (lua_type(L, index) == LUA_TNUMBER) {
        lua_Number n = lua_tonumber(L, index);
        const char *problem = number_bits(n, &o.bits);
        if (problem)
            raise(L, "int64: the number %f %s", n, problem);
    } else {
        raise(L, "int64: number or int64 expected, got %s", luaL_typename(L, index));
    }
    return o;
}

static void check_kinds(lua_State *L, int a, int b) {
    if (a != NUMBER && b != NUMBER && a != b)
        raise(L, "int64: cannot mix signed and unsigned (convert with :signed() or :unsigned())");
}

/* The operands at 1 and 2 and the kind of the result: the int64's. */
static int binary(lua_State *L, Operand *a, Operand *b) {
    *a = operand(L, 1);
    *b = operand(L, 2);
    check_kinds(L, a->kind, b->kind);
    return a->kind != NUMBER ? a->kind : b->kind;
}

static const luna_int64 *self(lua_State *L) {
    const luna_int64 *x = luna_int64_test(L, 1);
    if (!x)
        luaL_typerror(L, 1, "int64");
    return x;
}

static int push(lua_State *L, uint64_t bits, int kind) {
    luna_int64_push(L, bits, kind == UNSIGNED);
    return 1;
}

/* --- construction ---------------------------------------------------------- */

/* Parses [+-][0x]digits with `_` between digits. Returns NULL or why the
 * text is not a value of the kind. */
static const char *parse(const char *s, size_t length, int is_unsigned, uint64_t *out) {
    size_t i = 0;
    int negative = 0;
    if (i < length && (s[i] == '+' || s[i] == '-'))
        negative = s[i++] == '-';
    unsigned base = 10;
    if (i + 1 < length && s[i] == '0' && (s[i + 1] == 'x' || s[i + 1] == 'X')) {
        base = 16;
        i += 2;
    }
    uint64_t magnitude = 0;
    int digits = 0, overflow = 0;
    for (; i < length; ++i) {
        unsigned char c = (unsigned char)s[i];
        if (c == '_' && digits && i + 1 < length && s[i + 1] != '_') {
            continue;
        }
        unsigned d = c >= '0' && c <= '9'   ? c - '0'
                     : c >= 'a' && c <= 'f' ? c - 'a' + 10
                     : c >= 'A' && c <= 'F' ? c - 'A' + 10
                                            : 99;
        if (d >= base)
            return "is not an integer";
        if (magnitude > (UINT64_MAX - d) / base)
            overflow = 1;
        magnitude = magnitude * base + d;
        ++digits;
    }
    if (!digits)
        return "is not an integer";
    if (overflow)
        return "is out of range";
    if (is_unsigned) {
        if (negative && magnitude)
            return "is out of range";
        *out = magnitude;
    } else if (negative) {
        if (magnitude > (uint64_t)1 << 63)
            return "is out of range";
        *out = 0 - magnitude;
    } else {
        if (magnitude > (uint64_t)INT64_MAX)
            return "is out of range";
        *out = magnitude;
    }
    return NULL;
}

/* signed(v) / unsigned(v): v at index 1. */
static int construct(lua_State *L, int is_unsigned) {
    const char *name = is_unsigned ? "unsigned" : "signed";
    const char *func = is_unsigned ? "int64.unsigned" : "int64.signed";
    uint64_t bits = 0;
    const luna_int64 *x = luna_int64_test(L, 1);
    switch (x ? LUA_TUSERDATA : lua_type(L, 1)) {
    case LUA_TNUMBER: {
        lua_Number n = lua_tonumber(L, 1);
        const char *problem = number_bits(n, &bits);
        if (!problem && is_unsigned && n < 0)
            problem = "is negative";
        if (problem)
            return luna_std_fail(L, func, "invalid", "%f %s", n, problem);
        break;
    }
    case LUA_TSTRING: {
        size_t length;
        const char *text = lua_tolstring(L, 1, &length);
        const char *problem = parse(text, length, is_unsigned, &bits);
        if (problem)
            return luna_std_fail(L, func, "invalid", "\"%s\" %s", text, problem);
        break;
    }
    case LUA_TUSERDATA:
        bits = x->bits;
        if (x->is_unsigned != is_unsigned && (bits >> 63)) {
            char text[LUNA_INT64_DIGITS + 1];
            text[luna_int64_format(text, bits, x->is_unsigned, 10)] = '\0';
            return luna_std_fail(L, func, "invalid", "%s is out of range (reinterpret with :%s())", text, name);
        }
        break;
    default:
        return raise(L, "bad argument #1 to '%s' (number, string or int64 expected, got %s)", name,
                     lua_isnone(L, 1) ? "no value" : luaL_typename(L, 1));
    }
    return push(L, bits, is_unsigned ? UNSIGNED : SIGNED);
}

static int int64_signed(lua_State *L) {
    return construct(L, 0);
}

static int int64_unsigned(lua_State *L) {
    return construct(L, 1);
}

/* int64(v): __call of the module, whose first argument is the module. */
static int int64_call(lua_State *L) {
    lua_remove(L, 1);
    return construct(L, 0);
}

static int int64_is(lua_State *L) {
    lua_pushboolean(L, luna_int64_test(L, 1) != NULL);
    return 1;
}

/* Whether opts.endian (opts at `index`, a table or nil) is "big". */
static int big_endian(lua_State *L, int index) {
    if (lua_isnoneornil(L, index))
        return 0;
    luaL_checktype(L, index, LUA_TTABLE);
    lua_getfield(L, index, "endian");
    const char *endian = lua_tostring(L, -1);
    int big = 0;
    if (lua_isnil(L, -1) || (endian && strcmp(endian, "little") == 0))
        big = 0;
    else if (endian && strcmp(endian, "big") == 0)
        big = 1;
    else
        raise(L, "int64: endian must be \"little\" or \"big\"");
    lua_pop(L, 1);
    return big;
}

/* int64.from_bytes(s, opts?) */
static int int64_from_bytes(lua_State *L) {
    size_t length;
    const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &length);
    int big = big_endian(L, 2);
    int is_unsigned = 0;
    if (lua_istable(L, 2)) {
        lua_getfield(L, 2, "unsigned");
        is_unsigned = lua_toboolean(L, -1);
        lua_pop(L, 1);
    }
    if (length != 8)
        return luna_std_fail(L, "int64.from_bytes", "invalid", "8 bytes expected, got %d", (int)length);
    uint64_t bits = 0;
    for (int i = 0; i < 8; ++i)
        bits |= (uint64_t)s[big ? 7 - i : i] << (8 * i);
    return push(L, bits, is_unsigned ? UNSIGNED : SIGNED);
}

/* --- operators ------------------------------------------------------------- */

static int op_add(lua_State *L) {
    Operand a, b;
    int kind = binary(L, &a, &b);
    return push(L, a.bits + b.bits, kind);
}

static int op_sub(lua_State *L) {
    Operand a, b;
    int kind = binary(L, &a, &b);
    return push(L, a.bits - b.bits, kind);
}

static int op_mul(lua_State *L) {
    Operand a, b;
    int kind = binary(L, &a, &b);
    return push(L, a.bits * b.bits, kind);
}

/* Truncating division and its remainder (the dividend's sign), as in C and
 * Go. INT64_MIN / -1 wraps to INT64_MIN instead of trapping. */
static void divide(lua_State *L, uint64_t a, uint64_t b, int is_unsigned, uint64_t *quotient, uint64_t *remainder) {
    if (b == 0)
        raise(L, "int64: division by zero");
    if (is_unsigned) {
        *quotient = a / b;
        *remainder = a % b;
    } else if ((int64_t)b == -1) {
        *quotient = 0 - a;
        *remainder = 0;
    } else {
        *quotient = (uint64_t)((int64_t)a / (int64_t)b);
        *remainder = (uint64_t)((int64_t)a % (int64_t)b);
    }
}

static int op_div(lua_State *L) {
    Operand a, b;
    int kind = binary(L, &a, &b);
    uint64_t q, r;
    divide(L, a.bits, b.bits, kind == UNSIGNED, &q, &r);
    return push(L, q, kind);
}

static int op_mod(lua_State *L) {
    Operand a, b;
    int kind = binary(L, &a, &b);
    uint64_t q, r;
    divide(L, a.bits, b.bits, kind == UNSIGNED, &q, &r);
    return push(L, r, kind);
}

static int op_pow(lua_State *L) {
    Operand a, b;
    int kind = binary(L, &a, &b);
    uint64_t base = a.bits, exponent = b.bits, result = 1;
    if (b.kind != UNSIGNED && (int64_t)exponent < 0)
        return raise(L, "int64: negative exponent");
    while (exponent) {
        if (exponent & 1)
            result *= base;
        base *= base;
        exponent >>= 1;
    }
    return push(L, result, kind);
}

static int op_unm(lua_State *L) {
    const luna_int64 *x = self(L);
    return push(L, 0 - x->bits, x->is_unsigned ? UNSIGNED : SIGNED);
}

static int op_concat(lua_State *L) {
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (int i = 1; i <= 2; ++i) {
        const luna_int64 *x = luna_int64_test(L, i);
        if (x) {
            char text[LUNA_INT64_DIGITS];
            luaL_addlstring(&b, text, luna_int64_format(text, x->bits, x->is_unsigned, 10));
        } else if (lua_type(L, i) == LUA_TSTRING || lua_type(L, i) == LUA_TNUMBER) {
            size_t length;
            const char *s = lua_tolstring(L, i, &length);
            luaL_addlstring(&b, s, length);
        } else {
            return raise(L, "attempt to concatenate a %s value", luaL_typename(L, i));
        }
    }
    luaL_pushresult(&b);
    return 1;
}

static int op_tostring(lua_State *L) {
    const luna_int64 *x = self(L);
    char text[LUNA_INT64_DIGITS];
    lua_pushlstring(L, text, luna_int64_format(text, x->bits, x->is_unsigned, 10));
    return 1;
}

/* --- comparison ------------------------------------------------------------ */

#define UNORDERED 2

/* An int64 against any number, exactly: -1, 0, 1 or UNORDERED (nan). */
static int compare_number(uint64_t bits, int is_unsigned, lua_Number n) {
    if (n != n)
        return UNORDERED;
    double f = floor(n);
    if (is_unsigned) {
        if (n < 0)
            return 1;
        if (n >= TWO64)
            return -1;
        uint64_t whole = (uint64_t)f;
        if (bits != whole)
            return bits < whole ? -1 : 1;
    } else {
        if (n < -TWO63)
            return 1;
        if (n >= TWO63)
            return -1;
        int64_t value = (int64_t)bits, whole = (int64_t)f;
        if (value != whole)
            return value < whole ? -1 : 1;
    }
    return n > f ? -1 : 0;
}

/* The values at 1 (an int64) and 2 (an int64 or a number). */
static int compare(lua_State *L) {
    const luna_int64 *a = luna_int64_test(L, 1);
    const luna_int64 *b = luna_int64_test(L, 2);
    if (a && b) {
        check_kinds(L, a->is_unsigned, b->is_unsigned);
        if (a->bits == b->bits)
            return 0;
        if (a->is_unsigned)
            return a->bits < b->bits ? -1 : 1;
        return (int64_t)a->bits < (int64_t)b->bits ? -1 : 1;
    }
    if (a && lua_type(L, 2) == LUA_TNUMBER)
        return compare_number(a->bits, a->is_unsigned, lua_tonumber(L, 2));
    if (b && lua_type(L, 1) == LUA_TNUMBER) {
        int c = compare_number(b->bits, b->is_unsigned, lua_tonumber(L, 1));
        return c == UNORDERED ? c : -c;
    }
    return raise(L, "int64: number or int64 expected, got %s", luaL_typename(L, a ? 2 : 1));
}

static int op_lt(lua_State *L) {
    lua_pushboolean(L, compare(L) == -1);
    return 1;
}

static int op_le(lua_State *L) {
    int c = compare(L);
    lua_pushboolean(L, c == -1 || c == 0);
    return 1;
}

static int m_lt(lua_State *L) {
    self(L);
    return op_lt(L);
}

static int m_le(lua_State *L) {
    self(L);
    return op_le(L);
}

static int m_cmp(lua_State *L) {
    self(L);
    int c = compare(L);
    if (c == UNORDERED)
        return raise(L, "int64: cannot compare with nan");
    lua_pushinteger(L, c);
    return 1;
}

/* --- bit operations -------------------------------------------------------- */

static int m_band(lua_State *L) {
    self(L);
    Operand a, b;
    int kind = binary(L, &a, &b);
    return push(L, a.bits & b.bits, kind);
}

static int m_bor(lua_State *L) {
    self(L);
    Operand a, b;
    int kind = binary(L, &a, &b);
    return push(L, a.bits | b.bits, kind);
}

static int m_bxor(lua_State *L) {
    self(L);
    Operand a, b;
    int kind = binary(L, &a, &b);
    return push(L, a.bits ^ b.bits, kind);
}

static int m_bnot(lua_State *L) {
    const luna_int64 *x = self(L);
    return push(L, ~x->bits, x->is_unsigned ? UNSIGNED : SIGNED);
}

/* self and a shift count modulo 64. */
static const luna_int64 *shift_args(lua_State *L, unsigned *n) {
    const luna_int64 *x = self(L);
    *n = (unsigned)(operand(L, 2).bits & 63);
    return x;
}

static int m_lshift(lua_State *L) {
    unsigned n;
    const luna_int64 *x = shift_args(L, &n);
    return push(L, x->bits << n, x->is_unsigned ? UNSIGNED : SIGNED);
}

static int m_rshift(lua_State *L) {
    unsigned n;
    const luna_int64 *x = shift_args(L, &n);
    return push(L, x->bits >> n, x->is_unsigned ? UNSIGNED : SIGNED);
}

static int m_arshift(lua_State *L) {
    unsigned n;
    const luna_int64 *x = shift_args(L, &n);
    uint64_t shifted = x->bits >> n;
    if ((x->bits >> 63) && n)
        shifted |= ~(UINT64_MAX >> n);
    return push(L, shifted, x->is_unsigned ? UNSIGNED : SIGNED);
}

static int m_rol(lua_State *L) {
    unsigned n;
    const luna_int64 *x = shift_args(L, &n);
    return push(L, n ? (x->bits << n) | (x->bits >> (64 - n)) : x->bits, x->is_unsigned ? UNSIGNED : SIGNED);
}

static int m_ror(lua_State *L) {
    unsigned n;
    const luna_int64 *x = shift_args(L, &n);
    return push(L, n ? (x->bits >> n) | (x->bits << (64 - n)) : x->bits, x->is_unsigned ? UNSIGNED : SIGNED);
}

static int m_abs(lua_State *L) {
    const luna_int64 *x = self(L);
    uint64_t bits = !x->is_unsigned && (x->bits >> 63) ? 0 - x->bits : x->bits;
    return push(L, bits, x->is_unsigned ? UNSIGNED : SIGNED);
}

static int m_udiv(lua_State *L) {
    self(L);
    Operand a, b;
    int kind = binary(L, &a, &b);
    uint64_t q, r;
    divide(L, a.bits, b.bits, 1, &q, &r);
    return push(L, q, kind);
}

static int m_umod(lua_State *L) {
    self(L);
    Operand a, b;
    int kind = binary(L, &a, &b);
    uint64_t q, r;
    divide(L, a.bits, b.bits, 1, &q, &r);
    return push(L, r, kind);
}

/* --- conversion ------------------------------------------------------------ */

static int m_tostring(lua_State *L) {
    const luna_int64 *x = self(L);
    lua_Integer base = luaL_optinteger(L, 2, 10);
    if (base < 2 || base > 36)
        return raise(L, "bad argument #1 to 'tostring' (base must be 2..36)");
    char text[LUNA_INT64_DIGITS];
    lua_pushlstring(L, text, luna_int64_format(text, x->bits, x->is_unsigned, (int)base));
    return 1;
}

/* tohex(width?): `width` low hex digits (default and at most 16); a
 * negative width gives upper case, like bit.tohex. */
static int m_tohex(lua_State *L) {
    const luna_int64 *x = self(L);
    lua_Integer n = luaL_optinteger(L, 2, 16);
    const char *digits = "0123456789abcdef";
    if (n < 0) {
        n = -n;
        digits = "0123456789ABCDEF";
    }
    if (n > 16)
        n = 16;
    char text[16];
    uint64_t bits = x->bits;
    for (lua_Integer i = n - 1; i >= 0; --i) {
        text[i] = digits[bits & 15];
        bits >>= 4;
    }
    lua_pushlstring(L, text, (size_t)n);
    return 1;
}

/* The number if it is exact; nil, message, "invalid" otherwise. */
static int m_tonumber(lua_State *L) {
    const luna_int64 *x = self(L);
    int exact;
    double d;
    if (x->is_unsigned) {
        d = (double)x->bits;
        exact = d < TWO64 && (uint64_t)d == x->bits;
    } else {
        d = (double)(int64_t)x->bits;
        exact = d < TWO63 && (int64_t)d == (int64_t)x->bits;
    }
    if (!exact) {
        char text[LUNA_INT64_DIGITS + 1];
        text[luna_int64_format(text, x->bits, x->is_unsigned, 10)] = '\0';
        return luna_std_fail(L, "int64.tonumber", "invalid", "%s is not exact as a number", text);
    }
    lua_pushnumber(L, d);
    return 1;
}

static int m_tobytes(lua_State *L) {
    const luna_int64 *x = self(L);
    int big = big_endian(L, 2);
    char bytes[8];
    for (int i = 0; i < 8; ++i)
        bytes[big ? 7 - i : i] = (char)(x->bits >> (8 * i));
    lua_pushlstring(L, bytes, sizeof bytes);
    return 1;
}

static int m_signed(lua_State *L) {
    return push(L, self(L)->bits, SIGNED);
}

static int m_unsigned(lua_State *L) {
    return push(L, self(L)->bits, UNSIGNED);
}

static int m_is_unsigned(lua_State *L) {
    lua_pushboolean(L, self(L)->is_unsigned);
    return 1;
}

int luaopen_std_int64(lua_State *L) {
    static const luaL_Reg metamethods[] = {
        {"__add", op_add},       {"__sub", op_sub}, {"__mul", op_mul}, {"__div", op_div},
        {"__mod", op_mod},       {"__pow", op_pow}, {"__unm", op_unm}, {"__concat", op_concat},
        {"__tostring", op_tostring}, {"__lt", op_lt}, {"__le", op_le},   {NULL, NULL},
    };
    static const luaL_Reg methods[] = {
        {"lt", m_lt},           {"le", m_le},
        {"cmp", m_cmp},         {"band", m_band},
        {"bor", m_bor},         {"bxor", m_bxor},
        {"bnot", m_bnot},       {"lshift", m_lshift},
        {"rshift", m_rshift},   {"arshift", m_arshift},
        {"rol", m_rol},         {"ror", m_ror},
        {"abs", m_abs},         {"udiv", m_udiv},
        {"umod", m_umod},       {"tostring", m_tostring},
        {"tohex", m_tohex},     {"tonumber", m_tonumber},
        {"tobytes", m_tobytes}, {"signed", m_signed},
        {"unsigned", m_unsigned}, {"is_unsigned", m_is_unsigned},
        {NULL, NULL},
    };
    static const luaL_Reg functions[] = {
        {"signed", int64_signed},
        {"unsigned", int64_unsigned},
        {"is", int64_is},
        {"from_bytes", int64_from_bytes},
        {NULL, NULL},
    };

    luaL_newmetatable(L, LUNA_INT64_META);
    luaL_register(L, NULL, metamethods);
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pushliteral(L, "int64");
    lua_setfield(L, -2, "__metatable");
    lua_pop(L, 1);

    /* The intern cache: weak values, so unused values are collected. */
    lua_newtable(L);
    lua_newtable(L);
    lua_pushliteral(L, "v");
    lua_setfield(L, -2, "__mode");
    lua_setmetatable(L, -2);
    lua_setfield(L, LUA_REGISTRYINDEX, LUNA_INT64_CACHE);

    lua_newtable(L);
    luaL_register(L, NULL, functions);
    luna_int64_push(L, (uint64_t)INT64_MAX, 0);
    lua_setfield(L, -2, "max");
    luna_int64_push(L, (uint64_t)1 << 63, 0);
    lua_setfield(L, -2, "min");
    luna_int64_push(L, UINT64_MAX, 1);
    lua_setfield(L, -2, "umax");
    luna_int64_push(L, 0, 0);
    lua_setfield(L, -2, "zero");
    lua_newtable(L);
    lua_pushcfunction(L, int64_call);
    lua_setfield(L, -2, "__call");
    lua_setmetatable(L, -2);
    return 1;
}
