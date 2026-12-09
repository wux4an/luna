/*
 *  _______________________________________
 * / luna/src/std/bytes/native.c           \
 * |                                       |
 * | @std.bytes core: pack/unpack, buffer, |
 * | byte helpers                          |
 * |                                       |
 * | License: MPL 2.0                      |
 * |                                       |
 * \ Copyright (c) 2026 wux4an             /
 *  ---------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/int64.h"
#include "std/std.h"

#include "lauxlib.h"

#include <limits.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

/* The core of @std.bytes (internals/specs/std-bytes.md, @std.bytes.native):
 * pack/unpack, the buffer and the byte helpers written in C. The reader
 * and the plain-text helpers are in bytes.lua.
 *
 * The pack/unpack engine is adapted from Lua 5.3.6's lstrlib.c to Lua 5.1
 * and to @std.int64 for integers of 7 bytes or more:
 *
 *   Copyright (C) 1994-2020 Lua.org, PUC-Rio.
 *   Permission is hereby granted, free of charge, to any person obtaining
 *   a copy of this software and associated documentation files (the
 *   "Software"), to deal in the Software without restriction, including
 *   without limitation the rights to use, copy, modify, merge, publish,
 *   distribute, sublicense, and/or sell copies of the Software, and to
 *   permit persons to whom the Software is furnished to do so, subject to
 *   the following conditions: the above copyright notice and this
 *   permission notice shall be included in all copies or substantial
 *   portions of the Software. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT
 *   WARRANTY OF ANY KIND, EXPRESS OR IMPLIED. */

/* --- buffer ---------------------------------------------------------------- */

#define BUFFER_META "luna.bytes.buffer"

typedef struct {
    char *data;
    size_t length, capacity;
} Buffer;

static int buffer_gc(lua_State *L) {
    Buffer *b = (Buffer *)lua_touserdata(L, 1);
    free(b->data);
    b->data = NULL;
    b->length = b->capacity = 0;
    return 0;
}

static Buffer *buffer_new(lua_State *L) {
    Buffer *b = (Buffer *)lua_newuserdata(L, sizeof *b);
    b->data = NULL;
    b->length = b->capacity = 0;
    luaL_getmetatable(L, BUFFER_META);
    lua_setmetatable(L, -2);
    return b;
}

static Buffer *buffer_check(lua_State *L, int index) {
    return (Buffer *)luaL_checkudata(L, index, BUFFER_META);
}

/* Room for `extra` more bytes; returns where they go (the caller fills
 * them and adds them to `length`). */
static char *buffer_prep(lua_State *L, Buffer *b, size_t extra) {
    if (extra > SIZE_MAX - b->length)
        luaL_error(L, "bytes: buffer too large");
    if (b->length + extra > b->capacity) {
        size_t capacity = b->capacity ? b->capacity : 64;
        while (capacity < b->length + extra)
            capacity = capacity > SIZE_MAX / 2 ? b->length + extra : capacity * 2;
        char *data = (char *)realloc(b->data, capacity);
        if (!data)
            luaL_error(L, "bytes: out of memory");
        b->data = data;
        b->capacity = capacity;
    }
    return b->data + b->length;
}

static void buffer_add(lua_State *L, Buffer *b, const void *s, size_t n) {
    if (n) {
        memcpy(buffer_prep(L, b, n), s, n);
        b->length += n;
    }
}

static void buffer_addchar(lua_State *L, Buffer *b, char c) {
    *buffer_prep(L, b, 1) = c;
    b->length++;
}

/* --- integers and endianness ----------------------------------------------- */

static const union {
    int dummy;
    char little;
} native_endian = {1};

/* An integer argument: an int64, or a number that is an integer within
 * ±2^53. `negative` is the mathematical sign. */
static uint64_t integer_arg(lua_State *L, int arg, int *negative) {
    const luna_int64 *x = luna_int64_test(L, arg);
    if (x) {
        *negative = !x->is_unsigned && (x->bits >> 63);
        return x->bits;
    }
    if (lua_type(L, arg) == LUA_TNUMBER) {
        lua_Number n = lua_tonumber(L, arg);
        if (n != n || n != floor(n) || n > 9007199254740992.0 || n < -9007199254740992.0)
            luaL_argerror(L, arg, "number has no exact integer representation (use an int64)");
        *negative = n < 0;
        return (uint64_t)(int64_t)n;
    }
    luaL_typerror(L, arg, "integer");
    return 0;
}

/* Whether the value fits `size` bytes, signed or not. */
static int fits(uint64_t bits, int negative, int size, int is_signed) {
    if (is_signed) {
        if (size >= 9)
            return 1;
        if (size == 8)
            return negative || bits <= (uint64_t)INT64_MAX;
        uint64_t limit = (uint64_t)1 << (size * 8 - 1);
        return negative ? (int64_t)bits >= -(int64_t)limit : bits < limit;
    }
    if (negative)
        return 0;
    return size >= 8 || bits < (uint64_t)1 << (size * 8);
}

/* Appends `size` bytes of the value (sign-extended beyond 8 bytes). */
static void put_int(lua_State *L, Buffer *b, uint64_t bits, int negative, int size, int little) {
    char *out = buffer_prep(L, b, (size_t)size);
    for (int i = 0; i < size; ++i) {
        unsigned char byte = i < 8 ? (unsigned char)(bits >> (8 * i)) : negative ? 0xff : 0;
        out[little ? i : size - 1 - i] = (char)byte;
    }
    b->length += (size_t)size;
}

static void pack_int_arg(lua_State *L, Buffer *b, int arg, int size, int is_signed, int little) {
    int negative;
    uint64_t bits = integer_arg(L, arg, &negative);
    if (!fits(bits, negative, size, is_signed))
        luaL_argerror(L, arg, is_signed ? "integer overflow" : "unsigned overflow");
    put_int(L, b, bits, negative, size, little);
}

/* Copies `size` bytes, reversing them when `little` is not the native
 * order. */
static void copy_endian(char *dest, const char *src, int size, int little) {
    if (little == native_endian.little) {
        memcpy(dest, src, (size_t)size);
    } else {
        for (int i = 0; i < size; ++i)
            dest[size - 1 - i] = src[i];
    }
}

static void put_float(lua_State *L, Buffer *b, lua_Number n, int size, int little) {
    union {
        float f;
        double d;
        char bytes[sizeof(double)];
    } u;
    if (size == (int)sizeof(float))
        u.f = (float)n;
    else
        u.d = (double)n;
    char *out = buffer_prep(L, b, (size_t)size);
    copy_endian(out, u.bytes, size, little);
    b->length += (size_t)size;
}

static lua_Number get_float(const char *src, int size, int little) {
    union {
        float f;
        double d;
        char bytes[sizeof(double)];
    } u;
    copy_endian(u.bytes, src, size, little);
    return size == (int)sizeof(float) ? (lua_Number)u.f : (lua_Number)u.d;
}

/* --- the format language (Lua 5.3) ----------------------------------------- */

#define MAXINTSIZE 16
#define MAXSIZE ((size_t)INT_MAX)

struct cD {
    char c;
    union {
        double d;
        void *p;
        int64_t i;
    } u;
};
#define MAXALIGN (offsetof(struct cD, u))

typedef struct {
    lua_State *L;
    int little;
    int maxalign;
} Header;

typedef enum {
    Kint,       /* signed integers */
    Kuint,      /* unsigned integers */
    Kfloat,     /* floating-point numbers */
    Kchar,      /* fixed-length strings */
    Kstring,    /* strings with prefixed length */
    Kzstr,      /* zero-terminated strings */
    Kpadding,   /* padding */
    Kpaddalign, /* padding for alignment */
    Knop        /* no-op (configuration or spaces) */
} KOption;

static int digit(int c) {
    return '0' <= c && c <= '9';
}

static int getnum(const char **fmt, int df) {
    if (!digit(**fmt))
        return df;
    int a = 0;
    do {
        a = a * 10 + (*((*fmt)++) - '0');
    } while (digit(**fmt) && a <= ((int)MAXSIZE - 9) / 10);
    return a;
}

static int getnumlimit(Header *h, const char **fmt, int df) {
    int size = getnum(fmt, df);
    if (size > MAXINTSIZE || size <= 0)
        return luaL_error(h->L, "integral size (%d) out of limits [1,%d]", size, MAXINTSIZE);
    return size;
}

static void initheader(lua_State *L, Header *h) {
    h->L = L;
    h->little = native_endian.little;
    h->maxalign = 1;
}

static KOption getoption(Header *h, const char **fmt, int *size) {
    int opt = *((*fmt)++);
    *size = 0;
    switch (opt) {
    case 'b': *size = 1; return Kint;
    case 'B': *size = 1; return Kuint;
    case 'h': *size = (int)sizeof(short); return Kint;
    case 'H': *size = (int)sizeof(short); return Kuint;
    case 'l': *size = 8; return Kint; /* 8 bytes on every system: `long` is 4 on Windows */
    case 'L': *size = 8; return Kuint;
    case 'j': *size = 8; return Kint;
    case 'J': *size = 8; return Kuint;
    case 'T': *size = (int)sizeof(size_t); return Kuint;
    case 'f': *size = (int)sizeof(float); return Kfloat;
    case 'd': *size = (int)sizeof(double); return Kfloat;
    case 'n': *size = (int)sizeof(lua_Number); return Kfloat;
    case 'i': *size = getnumlimit(h, fmt, (int)sizeof(int)); return Kint;
    case 'I': *size = getnumlimit(h, fmt, (int)sizeof(int)); return Kuint;
    case 's': *size = getnumlimit(h, fmt, (int)sizeof(size_t)); return Kstring;
    case 'c':
        *size = getnum(fmt, -1);
        if (*size == -1)
            luaL_error(h->L, "missing size for format option 'c'");
        return Kchar;
    case 'z': return Kzstr;
    case 'x': *size = 1; return Kpadding;
    case 'X': return Kpaddalign;
    case ' ': break;
    case '<': h->little = 1; break;
    case '>': h->little = 0; break;
    case '=': h->little = native_endian.little; break;
    case '!': h->maxalign = getnumlimit(h, fmt, (int)MAXALIGN); break;
    default: luaL_error(h->L, "invalid format option '%c'", opt);
    }
    return Knop;
}

static KOption getdetails(Header *h, size_t totalsize, const char **fmt, int *psize, int *ntoalign) {
    KOption opt = getoption(h, fmt, psize);
    int align = *psize;
    if (opt == Kpaddalign) {
        if (**fmt == '\0' || getoption(h, fmt, &align) == Kchar || align == 0)
            luaL_argerror(h->L, 1, "invalid next option for option 'X'");
    }
    if (align <= 1 || opt == Kchar) {
        *ntoalign = 0;
    } else {
        if (align > h->maxalign)
            align = h->maxalign;
        if ((align & (align - 1)) != 0)
            luaL_argerror(h->L, 1, "format asks for alignment not power of 2");
        *ntoalign = (align - (int)(totalsize & (size_t)(align - 1))) & (align - 1);
    }
    return opt;
}

/* Appends the values from `arg` + 1 on, packed with the format at
 * `fmt_arg`. */
static void pack_into(lua_State *L, Buffer *b, int fmt_arg, int arg) {
    const char *fmt = luaL_checkstring(L, fmt_arg);
    Header h;
    size_t totalsize = 0;
    initheader(L, &h);
    while (*fmt != '\0') {
        int size, ntoalign;
        KOption opt = getdetails(&h, totalsize, &fmt, &size, &ntoalign);
        totalsize += (size_t)ntoalign + (size_t)size;
        while (ntoalign-- > 0)
            buffer_addchar(L, b, '\0');
        arg++;
        switch (opt) {
        case Kint:
        case Kuint:
            pack_int_arg(L, b, arg, size, opt == Kint, h.little);
            break;
        case Kfloat:
            put_float(L, b, luaL_checknumber(L, arg), size, h.little);
            break;
        case Kchar: {
            size_t len;
            const char *s = luaL_checklstring(L, arg, &len);
            luaL_argcheck(L, len <= (size_t)size, arg, "string longer than given size");
            buffer_add(L, b, s, len);
            while (len++ < (size_t)size)
                buffer_addchar(L, b, '\0');
            break;
        }
        case Kstring: {
            size_t len;
            const char *s = luaL_checklstring(L, arg, &len);
            luaL_argcheck(L, size >= (int)sizeof(size_t) || len < (size_t)1 << (size * 8), arg,
                          "string length does not fit in given size");
            put_int(L, b, (uint64_t)len, 0, size, h.little);
            buffer_add(L, b, s, len);
            totalsize += len;
            break;
        }
        case Kzstr: {
            size_t len;
            const char *s = luaL_checklstring(L, arg, &len);
            luaL_argcheck(L, strlen(s) == len, arg, "string contains zeros");
            buffer_add(L, b, s, len);
            buffer_addchar(L, b, '\0');
            totalsize += len + 1;
            break;
        }
        case Kpadding:
            buffer_addchar(L, b, '\0');
            /* fallthrough */
        case Kpaddalign:
        case Knop:
            arg--;
            break;
        }
    }
}

/* bytes.pack(fmt, ...) */
static int bytes_pack(lua_State *L) {
    Buffer *b = buffer_new(L); /* freed by its __gc, even on error */
    pack_into(L, b, 1, 1);
    lua_pushlstring(L, b->data ? b->data : "", b->length);
    return 1;
}

/* bytes.packsize(fmt) */
static int bytes_packsize(lua_State *L) {
    Header h;
    const char *fmt = luaL_checkstring(L, 1);
    size_t totalsize = 0;
    initheader(L, &h);
    while (*fmt != '\0') {
        int size, ntoalign;
        KOption opt = getdetails(&h, totalsize, &fmt, &size, &ntoalign);
        size += ntoalign;
        luaL_argcheck(L, totalsize <= MAXSIZE - (size_t)size, 1, "format result too large");
        totalsize += (size_t)size;
        if (opt == Kstring || opt == Kzstr)
            luaL_argerror(L, 1, "variable-length format");
    }
    lua_pushinteger(L, (lua_Integer)totalsize);
    return 1;
}

/* Reads a `size`-byte integer. Values that do not fit 64 bits are data
 * errors: returns 0 and leaves the message on the stack. */
static int get_int(lua_State *L, const char *src, int little, int size, int is_signed, uint64_t *out) {
    uint64_t res = 0;
    int limit = size <= 8 ? size : 8;
    for (int i = limit - 1; i >= 0; i--) {
        res <<= 8;
        res |= (uint64_t)(unsigned char)src[little ? i : size - 1 - i];
    }
    if (size < 8) {
        if (is_signed) {
            uint64_t mask = (uint64_t)1 << (size * 8 - 1);
            res = (res ^ mask) - mask;
        }
    } else if (size > 8) {
        int mask = (!is_signed || (int64_t)res >= 0) ? 0 : 0xff;
        for (int i = limit; i < size; i++) {
            if ((unsigned char)src[little ? i : size - 1 - i] != mask) {
                lua_pushfstring(L, "%d-byte integer does not fit into 64 bits", size);
                return 0;
            }
        }
    }
    *out = res;
    return 1;
}

/* Integers of 7 bytes or more are int64 (beyond 2^53); smaller ones are
 * numbers. */
static void push_int(lua_State *L, uint64_t bits, int size, int is_signed) {
    if (size >= 7)
        luna_int64_push(L, bits, !is_signed);
    else
        lua_pushnumber(L, is_signed ? (lua_Number)(int64_t)bits : (lua_Number)bits);
}

static lua_Integer posrelat(lua_Integer pos, size_t len) {
    if (pos >= 0)
        return pos;
    if ((size_t)0 - (size_t)pos > len)
        return 0;
    return (lua_Integer)len + pos + 1;
}

/* unpack(fmt, s, pos?) with the data errors (short data, integers that do
 * not fit) raised, or returned as nil, message when `soft`. */
static int unpack(lua_State *L, int soft) {
    Header h;
    const char *fmt = luaL_checkstring(L, 1);
    size_t ld;
    const char *data = luaL_checklstring(L, 2, &ld);
    size_t pos = (size_t)posrelat(luaL_optinteger(L, 3, 1), ld) - 1;
    int n = 0;
    luaL_argcheck(L, pos <= ld, 3, "initial position out of string");
    initheader(L, &h);
    while (*fmt != '\0') {
        int size, ntoalign;
        KOption opt = getdetails(&h, pos, &fmt, &size, &ntoalign);
        if ((size_t)ntoalign + (size_t)size > ~pos || pos + (size_t)ntoalign + (size_t)size > ld) {
            lua_pushfstring(L, "data string too short (%d bytes needed at byte %d, %d left)", ntoalign + size,
                            (int)pos + 1, (int)(ld - pos));
            goto data_error;
        }
        pos += (size_t)ntoalign;
        luaL_checkstack(L, 2, "too many results");
        n++;
        switch (opt) {
        case Kint:
        case Kuint: {
            uint64_t bits;
            if (!get_int(L, data + pos, h.little, size, opt == Kint, &bits))
                goto data_error;
            push_int(L, bits, size, opt == Kint);
            break;
        }
        case Kfloat:
            lua_pushnumber(L, get_float(data + pos, size, h.little));
            break;
        case Kchar:
            lua_pushlstring(L, data + pos, (size_t)size);
            break;
        case Kstring: {
            uint64_t len;
            if (!get_int(L, data + pos, h.little, size, 0, &len))
                goto data_error;
            if (len > ld - pos - (size_t)size) {
                lua_pushfstring(L, "data string too short (string of %d bytes at byte %d)", (int)len, (int)pos + 1);
                goto data_error;
            }
            lua_pushlstring(L, data + pos + size, (size_t)len);
            pos += (size_t)len;
            break;
        }
        case Kzstr: {
            size_t len = strlen(data + pos);
            if (pos + len >= ld) {
                lua_pushfstring(L, "unfinished string for format 'z' at byte %d", (int)pos + 1);
                goto data_error;
            }
            lua_pushlstring(L, data + pos, len);
            pos += len + 1;
            break;
        }
        case Kpaddalign:
        case Kpadding:
        case Knop:
            n--;
            break;
        }
        pos += (size_t)size;
    }
    lua_pushinteger(L, (lua_Integer)pos + 1);
    return n + 1;

data_error:
    if (soft) {
        lua_pushnil(L);
        lua_insert(L, -2);
        return 2;
    }
    return luaL_argerror(L, 2, lua_tostring(L, -1));
}

/* bytes.unpack(fmt, s, pos?) */
static int bytes_unpack(lua_State *L) {
    return unpack(L, 0);
}

/* core.try_unpack(fmt, s, pos?): the values and the next position, or
 * nil, message when the data is short or malformed (the reader). */
static int bytes_try_unpack(lua_State *L) {
    return unpack(L, 1);
}

/* --- buffer methods -------------------------------------------------------- */

/* bytes.buffer(initial?) */
static int bytes_buffer(lua_State *L) {
    size_t len = 0;
    const char *initial = luaL_optlstring(L, 1, "", &len);
    Buffer *b = buffer_new(L);
    buffer_add(L, b, initial, len);
    return 1;
}

static int buffer_write(lua_State *L) {
    Buffer *b = buffer_check(L, 1);
    int top = lua_gettop(L);
    for (int i = 2; i <= top; ++i) {
        const luna_int64 *x = luna_int64_test(L, i);
        if (x) {
            char text[LUNA_INT64_DIGITS];
            buffer_add(L, b, text, luna_int64_format(text, x->bits, x->is_unsigned, 10));
        } else if (lua_type(L, i) == LUA_TSTRING || lua_type(L, i) == LUA_TNUMBER) {
            size_t len;
            const char *s = lua_tolstring(L, i, &len);
            buffer_add(L, b, s, len);
        } else {
            luaL_typerror(L, i, "string or number");
        }
    }
    lua_settop(L, 1);
    return 1;
}

/* The endianness argument: "little" (default) or "big". */
static int little_arg(lua_State *L, int arg) {
    static const char *const names[] = {"little", "big", NULL};
    if (lua_isnoneornil(L, arg))
        return 1;
    if (lua_type(L, arg) != LUA_TSTRING)
        luaL_typerror(L, arg, "endian (\"little\" or \"big\")");
    const char *name = lua_tostring(L, arg);
    for (int i = 0; names[i]; ++i)
        if (strcmp(name, names[i]) == 0)
            return i == 0;
    return luaL_argerror(L, arg, "endian must be \"little\" or \"big\"");
}

/* write_<u|i><bits>(v, endian?): the size and signedness are upvalues. */
static int buffer_write_int(lua_State *L) {
    Buffer *b = buffer_check(L, 1);
    int size = (int)lua_tointeger(L, lua_upvalueindex(1));
    int is_signed = lua_toboolean(L, lua_upvalueindex(2));
    pack_int_arg(L, b, 2, size, is_signed, little_arg(L, 3));
    lua_settop(L, 1);
    return 1;
}

static int buffer_write_float(lua_State *L) {
    Buffer *b = buffer_check(L, 1);
    int size = (int)lua_tointeger(L, lua_upvalueindex(1));
    put_float(L, b, luaL_checknumber(L, 2), size, little_arg(L, 3));
    lua_settop(L, 1);
    return 1;
}

static int buffer_pack(lua_State *L) {
    Buffer *b = buffer_check(L, 1);
    pack_into(L, b, 2, 2);
    lua_settop(L, 1);
    return 1;
}

static int buffer_len(lua_State *L) {
    lua_pushinteger(L, (lua_Integer)buffer_check(L, 1)->length);
    return 1;
}

static int buffer_tostring(lua_State *L) {
    Buffer *b = buffer_check(L, 1);
    lua_pushlstring(L, b->data ? b->data : "", b->length);
    return 1;
}

static int buffer_describe(lua_State *L) {
    lua_pushfstring(L, "bytes.buffer (%d bytes)", (int)buffer_check(L, 1)->length);
    return 1;
}

/* string.sub's positions (Lua 5.1). */
static ptrdiff_t subpos(ptrdiff_t pos, size_t len) {
    if (pos < 0)
        pos += (ptrdiff_t)len + 1;
    return pos >= 0 ? pos : 0;
}

static int buffer_sub(lua_State *L) {
    Buffer *b = buffer_check(L, 1);
    ptrdiff_t start = subpos(luaL_checkinteger(L, 2), b->length);
    ptrdiff_t end = subpos(luaL_optinteger(L, 3, -1), b->length);
    if (start < 1)
        start = 1;
    if (end > (ptrdiff_t)b->length)
        end = (ptrdiff_t)b->length;
    if (start <= end)
        lua_pushlstring(L, b->data + start - 1, (size_t)(end - start + 1));
    else
        lua_pushliteral(L, "");
    return 1;
}

static int buffer_clear(lua_State *L) {
    buffer_check(L, 1)->length = 0;
    lua_settop(L, 1);
    return 1;
}

/* --- helpers --------------------------------------------------------------- */

static int bytes_xor(lua_State *L) {
    size_t la, lb;
    const char *a = luaL_checklstring(L, 1, &la);
    const char *b = luaL_checklstring(L, 2, &lb);
    if (la != lb)
        return luaL_error(L, "bytes.xor: strings must have the same length (%d and %d)", (int)la, (int)lb);
    Buffer *out = buffer_new(L);
    char *dest = buffer_prep(L, out, la);
    for (size_t i = 0; i < la; ++i)
        dest[i] = (char)(a[i] ^ b[i]);
    lua_pushlstring(L, dest, la);
    return 1;
}

static int bytes_starts_with(lua_State *L) {
    size_t ls, lp;
    const char *s = luaL_checklstring(L, 1, &ls);
    const char *p = luaL_checklstring(L, 2, &lp);
    lua_pushboolean(L, lp <= ls && memcmp(s, p, lp) == 0);
    return 1;
}

static int bytes_ends_with(lua_State *L) {
    size_t ls, lp;
    const char *s = luaL_checklstring(L, 1, &ls);
    const char *p = luaL_checklstring(L, 2, &lp);
    lua_pushboolean(L, lp <= ls && memcmp(s + ls - lp, p, lp) == 0);
    return 1;
}

static void add_sized(lua_State *L, const char *name, lua_CFunction f, int size, int is_signed) {
    lua_pushinteger(L, size);
    lua_pushboolean(L, is_signed);
    lua_pushcclosure(L, f, 2);
    lua_setfield(L, -2, name);
}

int luaopen_std_bytes_native(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"write", buffer_write}, {"pack", buffer_pack},   {"len", buffer_len}, {"tostring", buffer_tostring},
        {"sub", buffer_sub},     {"clear", buffer_clear}, {NULL, NULL},
    };
    static const luaL_Reg functions[] = {
        {"pack", bytes_pack},
        {"packsize", bytes_packsize},
        {"unpack", bytes_unpack},
        {"try_unpack", bytes_try_unpack},
        {"buffer", bytes_buffer},
        {"xor", bytes_xor},
        {"starts_with", bytes_starts_with},
        {"ends_with", bytes_ends_with},
        {NULL, NULL},
    };

    luaL_newmetatable(L, BUFFER_META);
    lua_pushcfunction(L, buffer_gc);
    lua_setfield(L, -2, "__gc");
    lua_pushcfunction(L, buffer_len);
    lua_setfield(L, -2, "__len");
    lua_pushcfunction(L, buffer_describe);
    lua_setfield(L, -2, "__tostring");
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    static const struct {
        const char *name;
        int size, is_signed;
    } ints[] = {
        {"write_u8", 1, 0},  {"write_u16", 2, 0}, {"write_u32", 4, 0}, {"write_u64", 8, 0},
        {"write_i8", 1, 1},  {"write_i16", 2, 1}, {"write_i32", 4, 1}, {"write_i64", 8, 1},
    };
    for (size_t i = 0; i < sizeof ints / sizeof ints[0]; ++i)
        add_sized(L, ints[i].name, buffer_write_int, ints[i].size, ints[i].is_signed);
    add_sized(L, "write_f32", buffer_write_float, 4, 0);
    add_sized(L, "write_f64", buffer_write_float, 8, 0);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);

    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
