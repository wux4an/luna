/*
 *  _________________________________________
 * / luna/src/std/encoding/native.c          \
 * |                                         |
 * | @std.encoding core: encoders and strict |
 * | decoders                                |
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

#include "std/errors.h"
#include "std/int64.h"
#include "std/std.h"

#include "lauxlib.h"

#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

/* The core of @std.encoding (internals/specs/std-encoding.md,
 * @std.encoding.native): table-driven encoders and strict decoders. A
 * decoder returns nil, "<func>: <what> at position <n>", "invalid" for the
 * first bad byte of its input; wrong argument types and unknown options
 * raise. Positions are 1-based byte offsets in the decoded text. */

/* --- arguments and errors -------------------------------------------------- */

/* Raises unless the value at `index` is nil or a table whose keys are all
 * in `allowed`. */
static void check_options(lua_State *L, int index, const char *func, const char *const *allowed) {
    if (lua_isnoneornil(L, index))
        return;
    luaL_checktype(L, index, LUA_TTABLE);
    lua_pushnil(L);
    while (lua_next(L, index)) {
        lua_pop(L, 1);
        int known = 0;
        if (lua_type(L, -1) == LUA_TSTRING) {
            const char *key = lua_tostring(L, -1);
            for (int i = 0; allowed[i]; ++i)
                known = known || strcmp(key, allowed[i]) == 0;
        }
        if (!known) {
            if (lua_type(L, -1) == LUA_TSTRING)
                luaL_error(L, "%s: unknown option '%s'", func, lua_tostring(L, -1));
            luaL_error(L, "%s: unknown option of type %s", func, luaL_typename(L, -1));
        }
    }
}

static int option_bool(lua_State *L, int index, const char *name, int fallback) {
    if (!lua_istable(L, index))
        return fallback;
    lua_getfield(L, index, name);
    int value = lua_isnil(L, -1) ? fallback : lua_toboolean(L, -1);
    lua_pop(L, 1);
    return value;
}

/* The string option `name`, or `fallback`. */
static const char *option_string(lua_State *L, int index, const char *func, const char *name, const char *fallback,
                                 size_t *length) {
    *length = strlen(fallback);
    if (!lua_istable(L, index))
        return fallback;
    lua_getfield(L, index, name);
    const char *value = fallback;
    if (lua_type(L, -1) == LUA_TSTRING)
        value = lua_tolstring(L, -1, length); /* kept alive by the options table */
    else if (!lua_isnil(L, -1))
        luaL_error(L, "%s: option '%s' must be a string", func, name);
    lua_pop(L, 1);
    return value;
}

/* A description of the byte for messages: 'x', '\n', '\0', '\200'. */
static void push_char(lua_State *L, unsigned char c) {
    switch (c) {
    case '\n': lua_pushliteral(L, "'\\n'"); return;
    case '\r': lua_pushliteral(L, "'\\r'"); return;
    case '\t': lua_pushliteral(L, "'\\t'"); return;
    case '\0': lua_pushliteral(L, "'\\0'"); return;
    default:
        if (c >= 32 && c < 127)
            lua_pushfstring(L, "'%c'", c);
        else
            lua_pushfstring(L, "'\\%d'", (int)c);
    }
}

static int bad_char(lua_State *L, const char *func, const char *s, size_t i) {
    push_char(L, (unsigned char)s[i]);
    const char *c = lua_tostring(L, -1);
    return luna_std_fail(L, func, "invalid", "invalid character %s at position %d", c, (int)i + 1);
}

/* A string argument: numbers are not accepted (no implicit conversion). */
static const char *check_string(lua_State *L, int index, size_t *length) {
    if (lua_type(L, index) != LUA_TSTRING)
        luaL_typerror(L, index, "string");
    return lua_tolstring(L, index, length);
}

static const char *hex_lower = "0123456789abcdef";
static const char *hex_upper = "0123456789ABCDEF";

static int hex_value(unsigned char c) {
    if (c >= '0' && c <= '9')
        return c - '0';
    if (c >= 'a' && c <= 'f')
        return c - 'a' + 10;
    if (c >= 'A' && c <= 'F')
        return c - 'A' + 10;
    return -1;
}

/* A reverse table: the value of each byte in `alphabet`, or -1. */
static void reverse_table(signed char table[256], const char *alphabet, int case_insensitive) {
    memset(table, -1, 256);
    for (int i = 0; alphabet[i]; ++i) {
        unsigned char c = (unsigned char)alphabet[i];
        table[c] = (signed char)i;
        if (case_insensitive && c >= 'A' && c <= 'Z')
            table[c - 'A' + 'a'] = (signed char)i;
    }
}

/* --- hex ------------------------------------------------------------------- */

static int hex_encode(lua_State *L) {
    static const char *const options[] = {"upper", NULL};
    size_t n;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &n);
    check_options(L, 2, "encoding.hex.encode", options);
    const char *digits = option_bool(L, 2, "upper", 0) ? hex_upper : hex_lower;
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (size_t i = 0; i < n; ++i) {
        luaL_addchar(&b, digits[s[i] >> 4]);
        luaL_addchar(&b, digits[s[i] & 15]);
    }
    luaL_pushresult(&b);
    return 1;
}

static int hex_decode(lua_State *L) {
    static const char *const options[] = {NULL};
    const char *func = "encoding.hex.decode";
    size_t n;
    const char *s = check_string(L, 1, &n);
    check_options(L, 2, func, options);
    for (size_t i = 0; i < n; ++i)
        if (hex_value((unsigned char)s[i]) < 0)
            return bad_char(L, func, s, i);
    if (n % 2)
        return luna_std_fail(L, func, "invalid", "odd length (%d)", (int)n);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (size_t i = 0; i < n; i += 2)
        luaL_addchar(&b, (char)(hex_value((unsigned char)s[i]) << 4 | hex_value((unsigned char)s[i + 1])));
    luaL_pushresult(&b);
    return 1;
}

/* --- base64 and base32 (RFC 4648) ------------------------------------------ */

static const char *b64_std = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
static const char *b64_url = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
static const char *b32_std = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
static const char *b32_hex = "0123456789ABCDEFGHIJKLMNOPQRSTUV";

/* Encodes with an alphabet of 2^bits symbols (bits = 6 or 5), in groups of
 * `group` symbols; `wrap` > 0 breaks lines every `wrap` symbols. */
static void encode_radix(lua_State *L, luaL_Buffer *b, const unsigned char *s, size_t n, const char *alphabet,
                         int bits, int group, int padding, lua_Integer wrap, const char *newline, size_t nl) {
    uint32_t acc = 0;
    int pending = 0;
    size_t out = 0, column = 0;
    (void)L;
#define EMIT(c)                                                                                                    \
    do {                                                                                                           \
        if (wrap > 0 && column == (size_t)wrap) {                                                                  \
            luaL_addlstring(b, newline, nl);                                                                       \
            column = 0;                                                                                            \
        }                                                                                                          \
        luaL_addchar(b, (c));                                                                                      \
        ++column;                                                                                                  \
        ++out;                                                                                                     \
    } while (0)
    for (size_t i = 0; i < n; ++i) {
        acc = acc << 8 | s[i];
        pending += 8;
        while (pending >= bits) {
            pending -= bits;
            EMIT(alphabet[(acc >> pending) & ((1u << bits) - 1)]);
        }
        acc &= (1u << pending) - 1;
    }
    if (pending > 0)
        EMIT(alphabet[(acc << (bits - pending)) & ((1u << bits) - 1)]);
    if (padding)
        while (out % (size_t)group)
            EMIT('=');
#undef EMIT
}

/* Decodes `s` with the reverse table; `group` symbols per block and the
 * valid remainders of data symbols in a block (`valid` has 1 for each
 * remainder allowed). Line breaks are skipped when `lines`. */
static int decode_radix(lua_State *L, const char *func, const char *s, size_t n, const signed char *table, int bits,
                        int group, const char *valid, int lines) {
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    uint32_t acc = 0;
    int pending = 0;
    size_t data = 0, pads = 0, last = 0;
    for (size_t i = 0; i < n; ++i) {
        unsigned char c = (unsigned char)s[i];
        if (lines && (c == '\r' || c == '\n'))
            continue;
        if (c == '=') {
            ++pads;
            continue;
        }
        if (pads || table[c] < 0)
            return bad_char(L, func, s, i);
        acc = acc << bits | (uint32_t)table[c];
        pending += bits;
        if (pending >= 8) {
            pending -= 8;
            luaL_addchar(&b, (char)(acc >> pending));
        }
        acc &= (1u << pending) - 1;
        ++data;
        last = i;
    }
    int remainder = (int)(data % (size_t)group);
    if (!valid[remainder])
        return luna_std_fail(L, func, "invalid", "invalid length (%d symbols)", (int)data);
    if (pads && (pads != (size_t)((group - remainder) % group)))
        return luna_std_fail(L, func, "invalid", "wrong padding (%d '=')", (int)pads);
    if (acc != 0)
        return luna_std_fail(L, func, "invalid", "non-zero trailing bits at position %d", (int)last + 1);
    luaL_pushresult(&b);
    return 1;
}

static int base64_encode(lua_State *L) {
    static const char *const options[] = {"url", "padding", "wrap", "newline", NULL};
    const char *func = "encoding.base64.encode";
    size_t n, nl;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &n);
    check_options(L, 2, func, options);
    lua_Integer wrap = 0;
    if (lua_istable(L, 2)) {
        lua_getfield(L, 2, "wrap");
        if (!lua_isnil(L, -1)) {
            wrap = lua_tointeger(L, -1);
            if (lua_type(L, -1) != LUA_TNUMBER || wrap <= 0)
                luaL_error(L, "%s: option 'wrap' must be a positive line length", func);
        }
        lua_pop(L, 1);
    }
    const char *newline = option_string(L, 2, func, "newline", "\n", &nl);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    encode_radix(L, &b, s, n, option_bool(L, 2, "url", 0) ? b64_url : b64_std, 6, 4, option_bool(L, 2, "padding", 1),
                 wrap, newline, nl);
    luaL_pushresult(&b);
    return 1;
}

static int base64_decode(lua_State *L) {
    static const char *const options[] = {"url", "wrap", "mime", NULL};
    static const char valid[4] = {1, 0, 1, 1};
    const char *func = "encoding.base64.decode";
    size_t n;
    const char *s = check_string(L, 1, &n);
    check_options(L, 2, func, options);
    signed char table[256];
    reverse_table(table, option_bool(L, 2, "url", 0) ? b64_url : b64_std, 0);
    int lines = option_bool(L, 2, "wrap", 0) || option_bool(L, 2, "mime", 0);
    return decode_radix(L, func, s, n, table, 6, 4, valid, lines);
}

static int base32_encode(lua_State *L) {
    static const char *const options[] = {"hex", "padding", NULL};
    size_t n;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &n);
    check_options(L, 2, "encoding.base32.encode", options);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    encode_radix(L, &b, s, n, option_bool(L, 2, "hex", 0) ? b32_hex : b32_std, 5, 8, option_bool(L, 2, "padding", 1),
                 0, "", 0);
    luaL_pushresult(&b);
    return 1;
}

static int base32_decode(lua_State *L) {
    static const char *const options[] = {"hex", NULL};
    static const char valid[8] = {1, 0, 1, 0, 1, 1, 0, 1};
    const char *func = "encoding.base32.decode";
    size_t n;
    const char *s = check_string(L, 1, &n);
    check_options(L, 2, func, options);
    signed char table[256];
    reverse_table(table, option_bool(L, 2, "hex", 0) ? b32_hex : b32_std, 1);
    return decode_radix(L, func, s, n, table, 5, 8, valid, 0);
}

/* --- base58 (Bitcoin) ------------------------------------------------------ */

static const char *b58 = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz";

/* A scratch block owned by a userdata, freed by the GC even on error. */
static unsigned char *scratch(lua_State *L, size_t size) {
    unsigned char *p = (unsigned char *)lua_newuserdata(L, size ? size : 1);
    memset(p, 0, size ? size : 1);
    return p;
}

static int base58_encode(lua_State *L) {
    static const char *const options[] = {NULL};
    size_t n;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &n);
    check_options(L, 2, "encoding.base58.encode", options);
    size_t zeros = 0;
    while (zeros < n && s[zeros] == 0)
        ++zeros;
    /* log(256) / log(58) < 1.37: digits in base 58, most significant first. */
    size_t size = (n - zeros) * 137 / 100 + 1, length = 0;
    unsigned char *digits = scratch(L, size);
    for (size_t i = zeros; i < n; ++i) {
        unsigned carry = s[i];
        size_t j = 0;
        for (; j < length || carry; ++j) {
            unsigned char *d = &digits[size - 1 - j];
            carry += 256u * *d;
            *d = (unsigned char)(carry % 58);
            carry /= 58;
        }
        length = j;
    }
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (size_t i = 0; i < zeros; ++i)
        luaL_addchar(&b, '1');
    for (size_t i = size - length; i < size; ++i)
        luaL_addchar(&b, b58[digits[i]]);
    luaL_pushresult(&b);
    return 1;
}

static int base58_decode(lua_State *L) {
    static const char *const options[] = {NULL};
    const char *func = "encoding.base58.decode";
    size_t n;
    const char *s = check_string(L, 1, &n);
    check_options(L, 2, func, options);
    signed char table[256];
    reverse_table(table, b58, 0);
    size_t ones = 0;
    while (ones < n && s[ones] == '1')
        ++ones;
    /* log(58) / log(256) < 0.733 */
    size_t size = (n - ones) * 733 / 1000 + 1, length = 0;
    unsigned char *bytes = scratch(L, size);
    for (size_t i = ones; i < n; ++i) {
        int value = table[(unsigned char)s[i]];
        if (value < 0)
            return bad_char(L, func, s, i);
        unsigned carry = (unsigned)value;
        size_t j = 0;
        for (; j < length || carry; ++j) {
            unsigned char *d = &bytes[size - 1 - j];
            carry += 58u * *d;
            *d = (unsigned char)(carry & 0xff);
            carry >>= 8;
        }
        length = j;
    }
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (size_t i = 0; i < ones; ++i)
        luaL_addchar(&b, '\0');
    luaL_addlstring(&b, (const char *)bytes + size - length, length);
    luaL_pushresult(&b);
    return 1;
}

/* --- ascii85 (Adobe) ------------------------------------------------------- */

static int ascii85_encode(lua_State *L) {
    static const char *const options[] = {"delimiters", NULL};
    size_t n;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &n);
    check_options(L, 2, "encoding.ascii85.encode", options);
    int delimiters = option_bool(L, 2, "delimiters", 0);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    if (delimiters)
        luaL_addstring(&b, "<~");
    for (size_t i = 0; i < n; i += 4) {
        size_t count = n - i < 4 ? n - i : 4;
        uint32_t value = 0;
        for (size_t k = 0; k < 4; ++k)
            value = value << 8 | (k < count ? s[i + k] : 0);
        if (value == 0 && count == 4) {
            luaL_addchar(&b, 'z');
            continue;
        }
        char group[5];
        for (int k = 4; k >= 0; --k) {
            group[k] = (char)('!' + value % 85);
            value /= 85;
        }
        luaL_addlstring(&b, group, count + 1);
    }
    if (delimiters)
        luaL_addstring(&b, "~>");
    luaL_pushresult(&b);
    return 1;
}

static int ascii85_decode(lua_State *L) {
    static const char *const options[] = {"delimiters", NULL};
    const char *func = "encoding.ascii85.decode";
    size_t n;
    const char *s = check_string(L, 1, &n);
    check_options(L, 2, func, options);
    size_t start = 0, end = n;
    if (option_bool(L, 2, "delimiters", 0)) {
        if (n < 4 || memcmp(s, "<~", 2) != 0 || memcmp(s + n - 2, "~>", 2) != 0)
            return luna_std_fail(L, func, "invalid", "missing <~ ~> delimiters");
        start = 2;
        end = n - 2;
    }
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    uint64_t value = 0;
    int count = 0;
    size_t group_start = start;
    for (size_t i = start; i <= end; ++i) {
        int final = i == end;
        unsigned char c = final ? 0 : (unsigned char)s[i];
        if (!final && (c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == '\f'))
            continue;
        if (!final && c == 'z') {
            if (count)
                return luna_std_fail(L, func, "invalid", "'z' inside a group at position %d", (int)i + 1);
            luaL_addlstring(&b, "\0\0\0\0", 4);
            continue;
        }
        if (!final) {
            if (c < '!' || c > 'u')
                return bad_char(L, func, s, i);
            if (count == 0)
                group_start = i;
            value = value * 85 + (uint64_t)(c - '!');
            if (++count < 5)
                continue;
        } else if (count == 0) {
            break;
        } else if (count == 1) {
            return luna_std_fail(L, func, "invalid", "a final group of one character at position %d",
                                 (int)group_start + 1);
        } else {
            for (int k = count; k < 5; ++k) /* pad with 'u' */
                value = value * 85 + 84;
        }
        if (value > UINT32_MAX)
            return luna_std_fail(L, func, "invalid", "group overflow at position %d", (int)group_start + 1);
        char bytes[4] = {(char)(value >> 24), (char)(value >> 16), (char)(value >> 8), (char)value};
        luaL_addlstring(&b, bytes, final ? (size_t)count - 1 : 4);
        value = 0;
        count = 0;
    }
    luaL_pushresult(&b);
    return 1;
}

/* --- varint (unsigned LEB128, zigzag) -------------------------------------- */

#define TWO53 9007199254740992.0

/* varint.encode(n, opts?): n is an integer number within ±2^53 or an int64. */
static int varint_encode(lua_State *L) {
    static const char *const options[] = {"zigzag", NULL};
    const char *func = "encoding.varint.encode";
    check_options(L, 2, func, options);
    int zigzag = option_bool(L, 2, "zigzag", 0);
    uint64_t bits;
    int negative;
    const luna_int64 *x = luna_int64_test(L, 1);
    if (x) {
        bits = x->bits;
        negative = !x->is_unsigned && (bits >> 63);
        if (zigzag && x->is_unsigned)
            luaL_error(L, "%s: zigzag needs a signed value", func);
    } else if (lua_type(L, 1) == LUA_TNUMBER) {
        lua_Number n = lua_tonumber(L, 1);
        if (n != n || n != floor(n))
            luaL_error(L, "%s: the number is not an integer", func);
        if (n > TWO53 || n < -TWO53)
            luaL_error(L, "%s: the number is beyond 2^53 (use an int64)", func);
        bits = (uint64_t)(int64_t)n;
        negative = n < 0;
    } else {
        return luaL_typerror(L, 1, "integer");
    }
    if (zigzag)
        bits = (bits << 1) ^ (negative ? UINT64_MAX : 0);
    else if (negative)
        luaL_error(L, "%s: negative value (use {zigzag = true})", func);
    char out[10];
    int length = 0;
    do {
        unsigned char byte = bits & 0x7f;
        bits >>= 7;
        out[length++] = (char)(bits ? byte | 0x80 : byte);
    } while (bits);
    lua_pushlstring(L, out, (size_t)length);
    return 1;
}

/* varint.decode(s, pos?, opts?) -> value, next position. `opts` may take
 * the place of `pos`. */
static int varint_decode(lua_State *L) {
    static const char *const options[] = {"zigzag", NULL};
    const char *func = "encoding.varint.decode";
    size_t n;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &n);
    int opts = lua_istable(L, 2) ? 2 : 3;
    lua_Integer pos = opts == 2 ? 1 : luaL_optinteger(L, 2, 1);
    check_options(L, opts, func, options);
    int zigzag = option_bool(L, opts, "zigzag", 0);
    luaL_argcheck(L, pos >= 1 && (size_t)pos <= n + 1, 2, "initial position out of string");
    size_t start = (size_t)pos - 1, i = start;
    uint64_t value = 0;
    for (int shift = 0;; shift += 7, ++i) {
        if (i >= n)
            return luna_std_fail(L, func, "invalid", "truncated varint at position %d", (int)start + 1);
        if (shift == 63 && s[i] > 1)
            return luna_std_fail(L, func, "invalid", "varint overflows 64 bits at position %d", (int)start + 1);
        value |= (uint64_t)(s[i] & 0x7f) << shift;
        if (!(s[i] & 0x80))
            break;
    }
    if (zigzag) {
        uint64_t bits = (value >> 1) ^ (0 - (value & 1));
        int64_t v = (int64_t)bits;
        if (v >= -(int64_t)TWO53 && v <= (int64_t)TWO53)
            lua_pushnumber(L, (lua_Number)v);
        else
            luna_int64_push(L, bits, 0);
    } else if (value <= (uint64_t)TWO53) {
        lua_pushnumber(L, (lua_Number)value);
    } else {
        luna_int64_push(L, value, 1);
    }
    lua_pushinteger(L, (lua_Integer)i + 2);
    return 2;
}

/* --- quoted-printable (RFC 2045) ------------------------------------------- */

static int qp_encode(lua_State *L) {
    static const char *const options[] = {"binary", NULL};
    size_t n;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &n);
    check_options(L, 2, "encoding.quoted_printable.encode", options);
    int binary = option_bool(L, 2, "binary", 0);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    size_t column = 0;
    for (size_t i = 0; i < n; ++i) {
        unsigned char c = s[i];
        size_t breaks = 0; /* length of a hard line break starting at i */
        if (!binary) {
            if (c == '\n')
                breaks = 1;
            else if (c == '\r' && i + 1 < n && s[i + 1] == '\n')
                breaks = 2;
        }
        if (breaks) {
            luaL_addlstring(&b, (const char *)s + i, breaks);
            i += breaks - 1;
            column = 0;
            continue;
        }
        /* Whitespace is literal unless it ends a line or the text. */
        int at_line_end = i + 1 == n || (!binary && (s[i + 1] == '\n' || (s[i + 1] == '\r' && i + 2 < n &&
                                                                             s[i + 2] == '\n')));
        int literal = (c >= 33 && c <= 126 && c != '=') || ((c == ' ' || c == '\t') && !at_line_end);
        size_t width = literal ? 1 : 3;
        /* A soft break keeps lines at 76 columns, the '=' included. Before
         * the last token of a line there is room up to 76. */
        size_t limit = at_line_end ? 76 : 75;
        if (column + width > limit) {
            luaL_addstring(&b, "=\r\n");
            column = 0;
        }
        if (literal) {
            luaL_addchar(&b, (char)c);
        } else {
            luaL_addchar(&b, '=');
            luaL_addchar(&b, hex_upper[c >> 4]);
            luaL_addchar(&b, hex_upper[c & 15]);
        }
        column += width;
    }
    luaL_pushresult(&b);
    return 1;
}

static int qp_decode(lua_State *L) {
    static const char *const options[] = {NULL};
    const char *func = "encoding.quoted_printable.decode";
    size_t n;
    const char *s = check_string(L, 1, &n);
    check_options(L, 2, func, options);
    /* The output is built in a userdata (never longer than the input) so
     * that trailing whitespace can be taken back at line ends. */
    char *out = (char *)scratch(L, n);
    size_t length = 0, spaces = 0; /* literal trailing whitespace in out */
    for (size_t i = 0; i < n; ++i) {
        unsigned char c = (unsigned char)s[i];
        if (c == '\n' || (c == '\r' && i + 1 < n && s[i + 1] == '\n')) {
            length -= spaces; /* transport padding */
            spaces = 0;
            size_t breaks = c == '\r' ? 2 : 1;
            memcpy(out + length, s + i, breaks);
            length += breaks;
            i += breaks - 1;
        } else if (c == '=') {
            size_t j = i + 1;
            if (j + 1 < n && hex_value((unsigned char)s[j]) >= 0 && hex_value((unsigned char)s[j + 1]) >= 0) {
                out[length++] = (char)(hex_value((unsigned char)s[j]) << 4 | hex_value((unsigned char)s[j + 1]));
                spaces = 0;
                i = j + 1;
                continue;
            }
            while (j < n && (s[j] == ' ' || s[j] == '\t'))
                ++j;
            if (j < n && s[j] == '\n') {
                i = j;
            } else if (j + 1 < n && s[j] == '\r' && s[j + 1] == '\n') {
                i = j + 1;
            } else {
                return luna_std_fail(L, func, "invalid", "invalid escape at position %d", (int)i + 1);
            }
            spaces = 0; /* a soft break: whitespace before the '=' is data */
        } else if (c == ' ' || c == '\t') {
            out[length++] = (char)c;
            ++spaces;
        } else if (c >= 33 && c <= 126) {
            out[length++] = (char)c;
            spaces = 0;
        } else {
            return bad_char(L, func, s, i);
        }
    }
    length -= spaces;
    lua_pushlstring(L, out, length);
    return 1;
}

/* --- percent (RFC 3986, forms) --------------------------------------------- */

static int unreserved(unsigned char c) {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '.' ||
           c == '_' || c == '~';
}

/* application/x-www-form-urlencoded's set (WHATWG URL). */
static int form_safe(unsigned char c) {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '*' || c == '-' ||
           c == '.' || c == '_';
}

static int percent_encode(lua_State *L) {
    static const char *const options[] = {"safe", "form", NULL};
    const char *func = "encoding.percent.encode";
    size_t n, ns;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &n);
    check_options(L, 2, func, options);
    const char *safe = option_string(L, 2, func, "safe", "", &ns);
    int form = option_bool(L, 2, "form", 0);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (size_t i = 0; i < n; ++i) {
        unsigned char c = s[i];
        if (form && c == ' ') {
            luaL_addchar(&b, '+');
        } else if ((form ? form_safe(c) : unreserved(c)) || (c && memchr(safe, c, ns))) {
            luaL_addchar(&b, (char)c);
        } else {
            luaL_addchar(&b, '%');
            luaL_addchar(&b, hex_upper[c >> 4]);
            luaL_addchar(&b, hex_upper[c & 15]);
        }
    }
    luaL_pushresult(&b);
    return 1;
}

static int percent_decode(lua_State *L) {
    static const char *const options[] = {"form", NULL};
    const char *func = "encoding.percent.decode";
    size_t n;
    const char *s = check_string(L, 1, &n);
    check_options(L, 2, func, options);
    int form = option_bool(L, 2, "form", 0);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (size_t i = 0; i < n; ++i) {
        unsigned char c = (unsigned char)s[i];
        if (c == '%') {
            if (i + 2 >= n || hex_value((unsigned char)s[i + 1]) < 0 || hex_value((unsigned char)s[i + 2]) < 0)
                return luna_std_fail(L, func, "invalid", "invalid escape at position %d", (int)i + 1);
            luaL_addchar(&b, (char)(hex_value((unsigned char)s[i + 1]) << 4 | hex_value((unsigned char)s[i + 2])));
            i += 2;
        } else if (form && c == '+') {
            luaL_addchar(&b, ' ');
        } else {
            luaL_addchar(&b, (char)c);
        }
    }
    luaL_pushresult(&b);
    return 1;
}

/* --- module ---------------------------------------------------------------- */

static void family(lua_State *L, const char *name, lua_CFunction encode, lua_CFunction decode) {
    lua_newtable(L);
    lua_pushcfunction(L, encode);
    lua_setfield(L, -2, "encode");
    lua_pushcfunction(L, decode);
    lua_setfield(L, -2, "decode");
    lua_setfield(L, -2, name);
}

int luaopen_std_encoding_native(lua_State *L) {
    lua_newtable(L);
    family(L, "hex", hex_encode, hex_decode);
    family(L, "base64", base64_encode, base64_decode);
    family(L, "base32", base32_encode, base32_decode);
    family(L, "base58", base58_encode, base58_decode);
    family(L, "ascii85", ascii85_encode, ascii85_decode);
    family(L, "varint", varint_encode, varint_decode);
    family(L, "quoted_printable", qp_encode, qp_decode);
    family(L, "percent", percent_encode, percent_decode);
    return 1;
}
