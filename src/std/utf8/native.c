/*
 *  ______________________________________
 * / luna/src/std/utf8/native.c           \
 * |                                      |
 * | @std.utf8 core: strict decoding, Lua |
 * | 5.3's utf8 and additions             |
 * |                                      |
 * | License: MPL 2.0                     |
 * |                                      |
 * \ Copyright (c) 2026 wux4an            /
 *  --------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"

#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

/* Generated from the UCD by scripts/xmake/unicode.lua (gitignored). */
#include "deps/unicode/tables.h"

/* The core of @std.utf8 (internals/specs/std-utf8.md, @std.utf8.native). Lua
 * 5.3's utf8 functions (ported from lutf8lib.c) and the additions, on one
 * strict decoder: RFC 3629, Unicode table 3-7 (no overlongs, no surrogates,
 * nothing above U+10FFFF). */

#define MAXUNICODE 0x10FFFFu

static int iscont(const char *p) {
    return (*(const unsigned char *)p & 0xC0) == 0x80;
}

/* Decodes the sequence at `s` (`n` bytes available). Returns its length
 * and stores the code point, or returns 0 and stores in `*bad` the length
 * of the maximal invalid subpart (at least 1): the bytes that began a
 * valid sequence before it broke. */
static size_t decode(const unsigned char *s, size_t n, uint32_t *cp, size_t *bad) {
    unsigned c = s[0];
    if (c < 0x80) {
        *cp = c;
        return 1;
    }
    size_t length;
    unsigned low = 0x80, high = 0xBF; /* the range of the second byte */
    if (c >= 0xC2 && c <= 0xDF) {
        length = 2;
    } else if (c >= 0xE0 && c <= 0xEF) {
        length = 3;
        if (c == 0xE0)
            low = 0xA0;
        else if (c == 0xED)
            high = 0x9F;
    } else if (c >= 0xF0 && c <= 0xF4) {
        length = 4;
        if (c == 0xF0)
            low = 0x90;
        else if (c == 0xF4)
            high = 0x8F;
    } else {
        *bad = 1;
        return 0;
    }
    uint32_t value = c & (0x7F >> length);
    for (size_t i = 1; i < length; ++i) {
        unsigned b = i < n ? s[i] : 0x100;
        unsigned lo = i == 1 ? low : 0x80, hi = i == 1 ? high : 0xBF;
        if (b < lo || b > hi) {
            *bad = i;
            return 0;
        }
        value = value << 6 | (b & 0x3F);
    }
    *cp = value;
    return length;
}

static size_t encode(char out[4], uint32_t cp) {
    if (cp < 0x80) {
        out[0] = (char)cp;
        return 1;
    }
    if (cp < 0x800) {
        out[0] = (char)(0xC0 | cp >> 6);
        out[1] = (char)(0x80 | (cp & 0x3F));
        return 2;
    }
    if (cp < 0x10000) {
        out[0] = (char)(0xE0 | cp >> 12);
        out[1] = (char)(0x80 | ((cp >> 6) & 0x3F));
        out[2] = (char)(0x80 | (cp & 0x3F));
        return 3;
    }
    out[0] = (char)(0xF0 | cp >> 18);
    out[1] = (char)(0x80 | ((cp >> 12) & 0x3F));
    out[2] = (char)(0x80 | ((cp >> 6) & 0x3F));
    out[3] = (char)(0x80 | (cp & 0x3F));
    return 4;
}

/* Text arguments: numbers are not converted. */
static const char *check_string(lua_State *L, int index, size_t *length) {
    if (lua_type(L, index) != LUA_TSTRING)
        luaL_typerror(L, index, "string");
    return lua_tolstring(L, index, length);
}

/* The byte offset (0-based) of the first invalid sequence, or `n`. */
static size_t first_invalid(const unsigned char *s, size_t n) {
    size_t i = 0;
    while (i < n) {
        uint32_t cp;
        size_t bad, length = decode(s + i, n - i, &cp, &bad);
        if (!length)
            return i;
        i += length;
    }
    return n;
}

static int fail_invalid(lua_State *L, const char *func, size_t at) {
    return luna_std_fail(L, func, "invalid", "invalid UTF-8 at position %d", (int)at + 1);
}

/* --- Lua 5.3 --------------------------------------------------------------- */

static lua_Integer u_posrelat(lua_Integer pos, size_t len) {
    if (pos >= 0)
        return pos;
    if ((size_t)0 - (size_t)pos > len)
        return 0;
    return (lua_Integer)len + pos + 1;
}

/* utf8.len(s, i?, j?) -> count, or nil, position of the first invalid
 * sequence. */
static int u_len(lua_State *L) {
    size_t len;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    lua_Integer posi = u_posrelat(luaL_optinteger(L, 2, 1), len);
    lua_Integer posj = u_posrelat(luaL_optinteger(L, 3, -1), len);
    luaL_argcheck(L, 1 <= posi && --posi <= (lua_Integer)len, 2, "initial position out of string");
    luaL_argcheck(L, --posj < (lua_Integer)len, 3, "final position out of string");
    lua_Integer n = 0;
    while (posi <= posj) {
        uint32_t cp;
        size_t bad, length = decode(s + posi, len - (size_t)posi, &cp, &bad);
        if (!length) {
            lua_pushnil(L);
            lua_pushinteger(L, posi + 1);
            return 2;
        }
        posi += (lua_Integer)length;
        n++;
    }
    lua_pushinteger(L, n);
    return 1;
}

/* utf8.codepoint(s, i?, j?) -> the code points of the characters starting
 * in [i, j]. */
static int u_codepoint(lua_State *L) {
    size_t len;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    lua_Integer posi = u_posrelat(luaL_optinteger(L, 2, 1), len);
    lua_Integer pose = u_posrelat(luaL_optinteger(L, 3, posi), len);
    luaL_argcheck(L, posi >= 1, 2, "out of range");
    luaL_argcheck(L, pose <= (lua_Integer)len, 3, "out of range");
    if (posi > pose)
        return 0;
    if (pose - posi >= INT_MAX)
        return luaL_error(L, "string slice too long");
    luaL_checkstack(L, (int)(pose - posi) + 1, "string slice too long");
    int n = 0;
    for (size_t i = (size_t)posi - 1; i < (size_t)pose;) {
        uint32_t cp;
        size_t bad, length = decode(s + i, len - i, &cp, &bad);
        if (!length)
            return luaL_error(L, "invalid UTF-8 code");
        lua_pushinteger(L, (lua_Integer)cp);
        n++;
        i += length;
    }
    return n;
}

/* utf8.char(...) */
static int u_char(lua_State *L) {
    int n = lua_gettop(L);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (int i = 1; i <= n; i++) {
        lua_Integer code = luaL_checkinteger(L, i);
        luaL_argcheck(L, 0 <= code && code <= (lua_Integer)MAXUNICODE, i, "value out of range");
        char out[4];
        luaL_addlstring(&b, out, encode(out, (uint32_t)code));
    }
    luaL_pushresult(&b);
    return 1;
}

/* utf8.offset(s, n, i?) -> the position where the n-th character counted
 * from position i starts; 0 means the character containing i. */
static int u_offset(lua_State *L) {
    size_t len;
    const char *s = check_string(L, 1, &len);
    lua_Integer n = luaL_checkinteger(L, 2);
    lua_Integer posi = n >= 0 ? 1 : (lua_Integer)len + 1;
    posi = u_posrelat(luaL_optinteger(L, 3, posi), len);
    luaL_argcheck(L, 1 <= posi && --posi <= (lua_Integer)len, 3, "position out of range");
    if (n == 0) {
        while (posi > 0 && iscont(s + posi))
            posi--;
    } else {
        if (iscont(s + posi))
            return luaL_error(L, "initial position is a continuation byte");
        if (n < 0) {
            while (n < 0 && posi > 0) {
                do {
                    posi--;
                } while (posi > 0 && iscont(s + posi));
                n++;
            }
        } else {
            n--;
            while (n > 0 && posi < (lua_Integer)len) {
                do {
                    posi++;
                } while (iscont(s + posi)); /* cannot pass the final '\0' */
                n--;
            }
        }
    }
    if (n == 0)
        lua_pushinteger(L, posi + 1);
    else
        lua_pushnil(L);
    return 1;
}

/* The iterator of utf8.codes: the control value is the position of the
 * previous character (0 at the start). */
static int iter_aux(lua_State *L) {
    size_t len;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    lua_Integer n = lua_tointeger(L, 2);
    size_t i = 0;
    uint32_t cp;
    size_t bad;
    if (n > 0) /* skip the previous character, valid already */
        i = (size_t)n - 1 + decode(s + n - 1, len - (size_t)n + 1, &cp, &bad);
    if (i >= len)
        return 0;
    if (!decode(s + i, len - i, &cp, &bad))
        return luaL_error(L, "invalid UTF-8 code");
    lua_pushinteger(L, (lua_Integer)i + 1);
    lua_pushinteger(L, (lua_Integer)cp);
    return 2;
}

static int u_codes(lua_State *L) {
    size_t len;
    check_string(L, 1, &len);
    lua_pushcfunction(L, iter_aux);
    lua_pushvalue(L, 1);
    lua_pushinteger(L, 0);
    return 3;
}

/* --- additions ------------------------------------------------------------- */

/* utf8.valid(s) -> true, or false, position */
static int u_valid(lua_State *L) {
    size_t len;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    size_t at = first_invalid(s, len);
    if (at == len) {
        lua_pushboolean(L, 1);
        return 1;
    }
    lua_pushboolean(L, 0);
    lua_pushinteger(L, (lua_Integer)at + 1);
    return 2;
}

/* string.sub's positions (Lua 5.1) over `count` characters. */
static lua_Integer sub_pos(lua_Integer pos, lua_Integer count) {
    if (pos < 0)
        pos += count + 1;
    return pos >= 0 ? pos : 0;
}

/* utf8.sub(s, i, j?) by characters. */
static int u_sub(lua_State *L) {
    size_t len;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    lua_Integer i = luaL_checkinteger(L, 2), j = luaL_optinteger(L, 3, -1);
    lua_Integer count = 0;
    for (size_t k = 0; k < len;) {
        uint32_t cp;
        size_t bad, length = decode(s + k, len - k, &cp, &bad);
        if (!length)
            return fail_invalid(L, "utf8.sub", k);
        k += length;
        count++;
    }
    i = sub_pos(i, count);
    j = sub_pos(j, count);
    if (i < 1)
        i = 1;
    if (j > count)
        j = count;
    if (i > j) {
        lua_pushliteral(L, "");
        return 1;
    }
    size_t k = 0, start = 0;
    for (lua_Integer c = 1; c <= j; ++c) {
        uint32_t cp;
        size_t bad;
        if (c == i)
            start = k;
        k += decode(s + k, len - k, &cp, &bad);
    }
    lua_pushlstring(L, (const char *)s + start, k - start);
    return 1;
}

/* utf8.reverse(s) by characters. */
static int u_reverse(lua_State *L) {
    size_t len;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    size_t at = first_invalid(s, len);
    if (at != len)
        return fail_invalid(L, "utf8.reverse", at);
    char *out = (char *)lua_newuserdata(L, len ? len : 1); /* collected later */
    for (size_t k = 0; k < len;) {
        uint32_t cp;
        size_t bad, length = decode(s + k, len - k, &cp, &bad);
        memcpy(out + len - k - length, s + k, length);
        k += length;
    }
    lua_pushlstring(L, out, len);
    return 1;
}

/* utf8.sanitize(s, replacement?): every maximal invalid subpart becomes
 * `replacement` (default U+FFFD). */
static int u_sanitize(lua_State *L) {
    size_t len, rlen = 3;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    const char *replacement = "\xEF\xBF\xBD";
    if (!lua_isnoneornil(L, 2))
        replacement = check_string(L, 2, &rlen);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (size_t k = 0; k < len;) {
        uint32_t cp;
        size_t bad, length = decode(s + k, len - k, &cp, &bad);
        if (length) {
            luaL_addlstring(&b, (const char *)s + k, length);
            k += length;
        } else {
            luaL_addlstring(&b, replacement, rlen);
            k += bad;
        }
    }
    luaL_pushresult(&b);
    return 1;
}

/* --- Unicode tables ------------------------------------------------------- */

static const ucd_props *props_of(uint32_t cp) {
    unsigned block = ucd_props_stage1[cp / UCD_BLOCK];
    return &ucd_props_records[ucd_props_stage2[block * UCD_BLOCK + cp % UCD_BLOCK]];
}

static const ucd_maps *maps_of(uint32_t cp) {
    unsigned block = ucd_maps_stage1[cp / UCD_BLOCK];
    return &ucd_maps_records[ucd_maps_stage2[block * UCD_BLOCK + cp % UCD_BLOCK]];
}

/* A growable array of code points owned by a userdata (freed by its __gc,
 * also when a Lua error interrupts the work). */
#define CODES_META "luna.utf8.codes"

typedef struct {
    uint32_t *data;
    size_t n, cap;
} Codes;

static int codes_gc(lua_State *L) {
    Codes *c = (Codes *)lua_touserdata(L, 1);
    free(c->data);
    c->data = NULL;
    return 0;
}

static Codes *codes_new(lua_State *L) {
    Codes *c = (Codes *)lua_newuserdata(L, sizeof *c);
    c->data = NULL;
    c->n = c->cap = 0;
    if (luaL_newmetatable(L, CODES_META)) {
        lua_pushcfunction(L, codes_gc);
        lua_setfield(L, -2, "__gc");
    }
    lua_setmetatable(L, -2);
    return c;
}

static void codes_push(lua_State *L, Codes *c, uint32_t cp) {
    if (c->n == c->cap) {
        size_t cap = c->cap ? c->cap * 2 : 64;
        uint32_t *data = (uint32_t *)realloc(c->data, cap * sizeof *data);
        if (!data)
            luaL_error(L, "utf8: out of memory");
        c->data = data;
        c->cap = cap;
    }
    c->data[c->n++] = cp;
}

/* The code points of the string at index 1, or NULL after pushing
 * nil, message, "invalid" (3 values) for the first invalid sequence. */
static Codes *decode_all(lua_State *L, const char *func) {
    size_t len;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    Codes *c = codes_new(L);
    for (size_t k = 0; k < len;) {
        uint32_t cp;
        size_t bad, length = decode(s + k, len - k, &cp, &bad);
        if (!length) {
            fail_invalid(L, func, k);
            return NULL;
        }
        codes_push(L, c, cp);
        k += length;
    }
    return c;
}

static int push_codes(lua_State *L, const Codes *c) {
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    for (size_t i = 0; i < c->n; ++i) {
        char out[4];
        luaL_addlstring(&b, out, encode(out, c->data[i]));
    }
    luaL_pushresult(&b);
    return 1;
}

/* Appends cp mapped by `m`: 0 is cp itself, a value below UCD_SEQUENCE a
 * delta, otherwise a sequence of the table. */
static void push_mapped(lua_State *L, Codes *out, uint32_t cp, int32_t m) {
    if (m >= UCD_SEQUENCE) {
        const uint32_t *seq = &ucd_sequences[m - UCD_SEQUENCE];
        for (uint32_t i = 1; i <= seq[0]; ++i)
            codes_push(L, out, seq[i]);
    } else {
        codes_push(L, out, (uint32_t)((int32_t)cp + m));
    }
}

enum { UPPER, LOWER, FOLD };

static int map_case(lua_State *L, int which, const char *func) {
    Codes *in = decode_all(L, func);
    if (!in)
        return 3;
    Codes *out = codes_new(L);
    for (size_t i = 0; i < in->n; ++i) {
        const ucd_maps *m = maps_of(in->data[i]);
        push_mapped(L, out, in->data[i], which == UPPER ? m->upper : which == LOWER ? m->lower : m->fold);
    }
    return push_codes(L, out);
}

static int u_upper(lua_State *L) {
    return map_case(L, UPPER, "utf8.upper");
}

static int u_lower(lua_State *L) {
    return map_case(L, LOWER, "utf8.lower");
}

static int u_fold(lua_State *L) {
    return map_case(L, FOLD, "utf8.fold");
}

/* --- normalization (UAX #15) ----------------------------------------------- */

#define S_BASE 0xAC00u
#define L_BASE 0x1100u
#define V_BASE 0x1161u
#define T_BASE 0x11A7u
#define L_COUNT 19u
#define V_COUNT 21u
#define T_COUNT 28u
#define N_COUNT (V_COUNT * T_COUNT)
#define S_COUNT (L_COUNT * N_COUNT)

/* Appends the full canonical decomposition of cp. */
static void decompose(lua_State *L, Codes *out, uint32_t cp) {
    if (cp - S_BASE < S_COUNT) { /* Hangul syllables are algorithmic */
        uint32_t index = cp - S_BASE;
        codes_push(L, out, L_BASE + index / N_COUNT);
        codes_push(L, out, V_BASE + (index % N_COUNT) / T_COUNT);
        if (index % T_COUNT)
            codes_push(L, out, T_BASE + index % T_COUNT);
        return;
    }
    if (props_of(cp)->decomposes) {
        size_t lo = 0, hi = sizeof ucd_decomposition_keys / sizeof ucd_decomposition_keys[0];
        while (lo < hi) {
            size_t mid = (lo + hi) / 2;
            if (ucd_decomposition_keys[mid] < cp)
                lo = mid + 1;
            else
                hi = mid;
        }
        const uint32_t *seq = &ucd_sequences[ucd_decomposition_values[lo]];
        for (uint32_t i = 1; i <= seq[0]; ++i)
            codes_push(L, out, seq[i]);
        return;
    }
    codes_push(L, out, cp);
}

/* NFD: decomposition, then the canonical ordering of every run of
 * non-starters by combining class (a stable insertion sort). */
static Codes *nfd(lua_State *L, const Codes *in) {
    Codes *out = codes_new(L);
    for (size_t i = 0; i < in->n; ++i)
        decompose(L, out, in->data[i]);
    for (size_t i = 1; i < out->n; ++i) {
        uint32_t cp = out->data[i];
        unsigned ccc = props_of(cp)->ccc;
        if (!ccc)
            continue;
        size_t j = i;
        while (j > 0 && props_of(out->data[j - 1])->ccc > ccc) {
            out->data[j] = out->data[j - 1];
            --j;
        }
        out->data[j] = cp;
    }
    return out;
}

/* The primary composite of (first, second), or 0. */
static uint32_t compose_pair(uint32_t first, uint32_t second) {
    if (first - L_BASE < L_COUNT && second - V_BASE < V_COUNT)
        return S_BASE + ((first - L_BASE) * V_COUNT + (second - V_BASE)) * T_COUNT;
    if (first - S_BASE < S_COUNT && (first - S_BASE) % T_COUNT == 0 && second - T_BASE - 1 < T_COUNT - 1)
        return first + (second - T_BASE);
    uint64_t key = (uint64_t)first * 0x200000u + second;
    size_t lo = 0, hi = sizeof ucd_compose_keys / sizeof ucd_compose_keys[0];
    while (lo < hi) {
        size_t mid = (lo + hi) / 2;
        if (ucd_compose_keys[mid] < key)
            lo = mid + 1;
        else
            hi = mid;
    }
    return lo < sizeof ucd_compose_keys / sizeof ucd_compose_keys[0] && ucd_compose_keys[lo] == key
               ? ucd_compose_values[lo]
               : 0;
}

/* NFC: NFD, then canonical composition in place. A character composes
 * with the last starter when nothing between them blocks it: the previous
 * character is the starter itself or has a lower combining class. */
static void compose(Codes *c) {
    if (!c->n)
        return;
    size_t starter = 0, out = 1;
    int has_starter = props_of(c->data[0])->ccc == 0;
    unsigned last = props_of(c->data[0])->ccc; /* class of the last character kept */
    for (size_t i = 1; i < c->n; ++i) {
        uint32_t cp = c->data[i];
        unsigned ccc = props_of(cp)->ccc;
        /* Characters kept after the starter are non-starters in canonical
         * order, so the last one decides whether cp is blocked. */
        int blocked = out - 1 != starter && (last == 0 || last >= ccc);
        if (has_starter && !blocked) {
            uint32_t composite = compose_pair(c->data[starter], cp);
            if (composite) {
                c->data[starter] = composite;
                continue;
            }
        }
        if (!ccc) {
            starter = out;
            has_starter = 1;
        }
        last = ccc;
        c->data[out++] = cp;
    }
    c->n = out;
}

static int u_nfd(lua_State *L) {
    Codes *in = decode_all(L, "utf8.nfd");
    if (!in)
        return 3;
    return push_codes(L, nfd(L, in));
}

static int u_nfc(lua_State *L) {
    Codes *in = decode_all(L, "utf8.nfc");
    if (!in)
        return 3;
    Codes *out = nfd(L, in);
    compose(out);
    return push_codes(L, out);
}

/* --- width ----------------------------------------------------------------- */

/* The columns of `s`, or -1 with `*at` at the first invalid sequence. */
static lua_Integer columns_of(const unsigned char *s, size_t len, size_t *at) {
    lua_Integer total = 0;
    for (size_t k = 0; k < len;) {
        uint32_t cp;
        size_t bad, length = decode(s + k, len - k, &cp, &bad);
        if (!length) {
            *at = k;
            return -1;
        }
        total += props_of(cp)->width;
        k += length;
    }
    return total;
}

static int u_width(lua_State *L) {
    size_t len, at;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    lua_Integer width = columns_of(s, len, &at);
    if (width < 0)
        return fail_invalid(L, "utf8.width", at);
    lua_pushinteger(L, width);
    return 1;
}

/* The longest prefix of `s` (valid UTF-8) at most `columns` wide. */
static size_t prefix_within(const unsigned char *s, size_t len, lua_Integer columns) {
    lua_Integer used = 0;
    size_t k = 0;
    while (k < len) {
        uint32_t cp;
        size_t bad, length = decode(s + k, len - k, &cp, &bad);
        if (used + props_of(cp)->width > columns)
            break;
        used += props_of(cp)->width;
        k += length;
    }
    return k;
}

/* utf8.truncate(s, columns, tail?) */
static int u_truncate(lua_State *L) {
    size_t len, tlen = 0, at;
    const unsigned char *s = (const unsigned char *)check_string(L, 1, &len);
    lua_Integer columns = luaL_checkinteger(L, 2);
    luaL_argcheck(L, columns >= 0, 2, "columns must not be negative");
    const unsigned char *tail = (const unsigned char *)"";
    if (!lua_isnoneornil(L, 3))
        tail = (const unsigned char *)check_string(L, 3, &tlen);
    lua_Integer width = columns_of(s, len, &at);
    if (width < 0)
        return fail_invalid(L, "utf8.truncate", at);
    if (width <= columns) {
        lua_settop(L, 1);
        return 1;
    }
    lua_Integer tail_width = columns_of(tail, tlen, &at);
    if (tail_width < 0)
        return fail_invalid(L, "utf8.truncate", at);
    if (tail_width > columns) { /* only part of the tail fits */
        lua_pushlstring(L, (const char *)tail, prefix_within(tail, tlen, columns));
        return 1;
    }
    lua_pushlstring(L, (const char *)s, prefix_within(s, len, columns - tail_width));
    lua_pushlstring(L, (const char *)tail, tlen);
    lua_concat(L, 2);
    return 1;
}

int luaopen_std_utf8_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"len", u_len},     {"codepoint", u_codepoint}, {"char", u_char},       {"offset", u_offset},
        {"codes", u_codes}, {"valid", u_valid},         {"sub", u_sub},         {"reverse", u_reverse},
        {"sanitize", u_sanitize}, {"width", u_width}, {"truncate", u_truncate}, {"upper", u_upper},
        {"lower", u_lower},       {"fold", u_fold},   {"nfc", u_nfc},           {"nfd", u_nfd},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    /* %z is Lua 5.1's class for '\0': its patterns end at a literal zero. */
    lua_pushliteral(L, "[%z\1-\x7F\xC2-\xF4][\x80-\xBF]*");
    lua_setfield(L, -2, "charpattern");
    lua_pushliteral(L, UCD_VERSION);
    lua_setfield(L, -2, "unicode");
    return 1;
}
