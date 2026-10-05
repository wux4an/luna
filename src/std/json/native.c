/*
 *  _______________________________________
 * / luna/src/std/json/native.c            \
 * |                                       |
 * | @std.json: JSON encode/decode (cJSON) |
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

#include "std/std.h"
#include "std/errors.h"
#include "std/int64.h"

#include "deps/cjson/cJSON.h"

#include "lauxlib.h"

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Upvalues of every function of the module. */
#define NULL_SENTINEL lua_upvalueindex(1) /* json.null */
#define ARRAY_MT lua_upvalueindex(2)      /* metatable that marks arrays */

/* cJSON tree in a userdata with __gc: if a Lua error cuts the conversion
 * short (invalid value, out of memory), the tree is freed anyway. */
typedef struct {
    cJSON *root;
} Tree;

static int tree_gc(lua_State *L) {
    Tree *tree = (Tree *)lua_touserdata(L, 1);
    cJSON_Delete(tree->root);
    tree->root = NULL;
    return 0;
}

static Tree *new_tree(lua_State *L) {
    Tree *tree = (Tree *)lua_newuserdata(L, sizeof(Tree));
    tree->root = NULL;
    if (luaL_newmetatable(L, "std.json.tree")) {
        lua_pushcfunction(L, tree_gc);
        lua_setfield(L, -2, "__gc");
    }
    lua_setmetatable(L, -2);
    return tree;
}

/* --- encode ---------------------------------------------------------------- */

typedef struct {
    lua_State *L;
    int path;     /* index of the table with the keys of the current path */
    int visiting; /* index of the set of tables on the current path (cycles) */
    int depth;
} Encoder;

/* Encode error with the value's path: "json.encode: at .a[2]: ...". */
static int encode_error(Encoder *e, const char *message) {
    lua_State *L = e->L;
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    luaL_addstring(&b, "json.encode: ");
    if (e->depth > 0) {
        luaL_addstring(&b, "at ");
        for (int i = 1; i <= e->depth; ++i) {
            lua_rawgeti(L, e->path, i);
            if (lua_type(L, -1) == LUA_TSTRING) {
                const char *key = lua_tostring(L, -1);
                lua_pop(L, 1);
                luaL_addchar(&b, '.');
                luaL_addstring(&b, key);
            } else {
                lua_Number index = lua_tonumber(L, -1);
                lua_pop(L, 1);
                lua_pushfstring(L, "[%d]", (int)index);
                luaL_addvalue(&b);
            }
        }
        luaL_addstring(&b, ": ");
    }
    luaL_addstring(&b, message);
    luaL_pushresult(&b);
    return lua_error(L);
}

static cJSON *encode_value(Encoder *e, int index);

/* Is the table at index an array? Yes if it is marked, or if its keys are
 * exactly 1..n with n >= 1. */
static int is_array(Encoder *e, int index, int *length) {
    lua_State *L = e->L;
    *length = (int)lua_objlen(L, index);
    if (lua_getmetatable(L, index)) {
        int marked = lua_rawequal(L, -1, ARRAY_MT);
        lua_pop(L, 1);
        if (marked)
            return 1;
    }
    if (*length == 0)
        return 0;
    int count = 0;
    lua_pushnil(L);
    while (lua_next(L, index) != 0) {
        lua_pop(L, 1);
        if (lua_type(L, -1) != LUA_TNUMBER) {
            lua_pop(L, 1);
            return 0;
        }
        lua_Number key = lua_tonumber(L, -1);
        if (key != floor(key) || key < 1 || key > *length) {
            lua_pop(L, 1);
            return 0;
        }
        ++count;
    }
    return count == *length;
}

static void push_path(Encoder *e, int key_index) {
    lua_pushvalue(e->L, key_index);
    lua_rawseti(e->L, e->path, e->depth);
}

/* Builds the node of the table at index inside tree (which owns the node
 * from its creation: if a value inside raises an error, its __gc frees it). */
static void encode_table(Encoder *e, int index, Tree *tree) {
    lua_State *L = e->L;
    if (e->depth >= CJSON_NESTING_LIMIT) {
        e->depth = 0; /* no path: it would have CJSON_NESTING_LIMIT components */
        lua_pushfstring(L, "nesting deeper than %d", CJSON_NESTING_LIMIT);
        encode_error(e, lua_tostring(L, -1));
    }
    lua_pushvalue(L, index);
    lua_rawget(L, e->visiting);
    if (lua_toboolean(L, -1))
        encode_error(e, "table with a cycle");
    lua_pop(L, 1);
    lua_pushvalue(L, index);
    lua_pushboolean(L, 1);
    lua_rawset(L, e->visiting);
    luaL_checkstack(L, 8, "json.encode: nesting too deep");

    int length;
    cJSON *node;
    if (is_array(e, index, &length)) {
        node = tree->root = cJSON_CreateArray();
        if (!node)
            luaL_error(L, "json.encode: out of memory");
        e->depth++;
        for (int i = 1; i <= length; ++i) {
            lua_pushinteger(L, i);
            push_path(e, lua_gettop(L));
            lua_rawgeti(L, index, i);
            cJSON *item = encode_value(e, lua_gettop(L));
            cJSON_AddItemToArray(node, item);
            lua_pop(L, 2);
        }
        e->depth--;
    } else {
        node = tree->root = cJSON_CreateObject();
        if (!node)
            luaL_error(L, "json.encode: out of memory");
        e->depth++;
        lua_pushnil(L);
        while (lua_next(L, index) != 0) {
            int key = lua_gettop(L) - 1;
            int type = lua_type(L, key);
            if (type != LUA_TSTRING && type != LUA_TNUMBER) {
                e->depth--; /* the path is the table's */
                lua_pushfstring(L, "unsupported key of type %s", lua_typename(L, type));
                encode_error(e, lua_tostring(L, -1));
            }
            /* Copy: lua_tostring converts in place and would break lua_next. */
            lua_pushvalue(L, key);
            const char *name = lua_tostring(L, -1);
            push_path(e, lua_gettop(L));
            cJSON *item = encode_value(e, key + 1);
            if (!cJSON_AddItemToObject(node, name, item)) {
                cJSON_Delete(item);
                luaL_error(L, "json.encode: out of memory");
            }
            lua_pop(L, 2); /* key copy and value */
        }
        e->depth--;
    }
    lua_pushvalue(L, index);
    lua_pushnil(L);
    lua_rawset(L, e->visiting);
}

/* New node (without a parent) for the value at index; the caller attaches
 * it right away, with no Lua errors in between. On error it raises, and
 * whatever was built so far is freed by the __gc of its Tree. */
static cJSON *encode_value(Encoder *e, int index) {
    lua_State *L = e->L;
    cJSON *node = NULL;
    switch (lua_type(L, index)) {
    case LUA_TSTRING: {
        size_t size;
        const char *text = lua_tolstring(L, index, &size);
        if (strlen(text) != size)
            encode_error(e, "string with a NUL byte is not supported");
        node = cJSON_CreateString(text);
        break;
    }
    case LUA_TNUMBER: {
        lua_Number number = lua_tonumber(L, index);
        if (isnan(number) || isinf(number))
            encode_error(e, isnan(number) ? "unrepresentable number (nan)" : "unrepresentable number (inf)");
        node = cJSON_CreateNumber(number);
        break;
    }
    case LUA_TBOOLEAN:
        node = cJSON_CreateBool(lua_toboolean(L, index));
        break;
    case LUA_TTABLE: {
        Tree *tree = new_tree(L);
        encode_table(e, index, tree);
        node = tree->root;
        tree->root = NULL; /* handed over to the caller */
        lua_pop(L, 1);
        break;
    }
    default: {
        if (lua_rawequal(L, index, NULL_SENTINEL)) {
            node = cJSON_CreateNull();
            break;
        }
        /* An int64 (std/int64.h) is written exactly, as a raw number. */
        const luna_int64 *x = luna_int64_test(L, index);
        if (x) {
            char text[LUNA_INT64_DIGITS + 1];
            text[luna_int64_format(text, x->bits, x->is_unsigned, 10)] = '\0';
            node = cJSON_CreateRaw(text);
            break;
        }
        lua_pushfstring(L, "unsupported value of type %s", luaL_typename(L, index));
        encode_error(e, lua_tostring(L, -1));
    }
    }
    if (!node)
        luaL_error(L, "json.encode: out of memory");
    return node;
}

/* json.encode(value, opts?) -> string */
static int json_encode(lua_State *L) {
    luaL_checkany(L, 1);
    int pretty = 0;
    if (!lua_isnoneornil(L, 2)) {
        luaL_checktype(L, 2, LUA_TTABLE);
        lua_getfield(L, 2, "pretty");
        pretty = lua_toboolean(L, -1);
        lua_pop(L, 1);
    }
    lua_settop(L, 1);
    Encoder e = {L, 0, 0, 0};
    lua_newtable(L);
    e.path = lua_gettop(L);
    lua_newtable(L);
    e.visiting = lua_gettop(L);
    Tree *tree = new_tree(L);
    tree->root = encode_value(&e, 1);

    char *text = pretty ? cJSON_Print(tree->root) : cJSON_PrintUnformatted(tree->root);
    if (!text)
        return luaL_error(L, "json.encode: out of memory");
    lua_pushstring(L, text);
    cJSON_free(text);
    return 1;
}

/* --- decode ----------------------------------------------------------------
 * luna's own decoder: RFC 8259, plus comments and trailing commas (JSONC)
 * on request, with integers kept exact (int64 beyond 2^53) and every error
 * at its position. Values go straight to the Lua stack. */

#define MAX_DEPTH 1000

typedef struct {
    lua_State *L;
    const char *start, *p, *end;
    int comments; /* JSONC: comments and trailing commas */
    int int64;    /* integers beyond 2^53 as int64 */
    int depth;
    const char *error_at; /* where it failed */
    const char *what;     /* what failed, or NULL: describe the byte there */
} Decoder;

static int failed(Decoder *d, const char *at, const char *what) {
    d->error_at = at;
    d->what = what;
    return 0;
}

/* Whitespace, and comments with JSONC. */
static int skip(Decoder *d) {
    for (;;) {
        while (d->p < d->end && (*d->p == ' ' || *d->p == '\t' || *d->p == '\n' || *d->p == '\r'))
            ++d->p;
        if (!d->comments || d->p + 1 >= d->end || d->p[0] != '/')
            return 1;
        if (d->p[1] == '/') {
            while (d->p < d->end && *d->p != '\n')
                ++d->p;
        } else if (d->p[1] == '*') {
            const char *open = d->p;
            d->p += 2;
            while (d->p + 1 < d->end && !(d->p[0] == '*' && d->p[1] == '/'))
                ++d->p;
            if (d->p + 1 >= d->end)
                return failed(d, open, "unterminated comment");
            d->p += 2;
        } else {
            return 1;
        }
    }
}

static int decode_value(Decoder *d);

/* The UTF-8 sequence at p is valid: returns its length, or 0. */
static size_t utf8_length(const unsigned char *p, const unsigned char *end) {
    unsigned c = p[0];
    size_t n;
    unsigned min;
    if (c < 0x80)
        return 1;
    if ((c & 0xE0) == 0xC0)
        n = 2, min = 0x80, c &= 0x1F;
    else if ((c & 0xF0) == 0xE0)
        n = 3, min = 0x800, c &= 0x0F;
    else if ((c & 0xF8) == 0xF0)
        n = 4, min = 0x10000, c &= 0x07;
    else
        return 0;
    if ((size_t)(end - p) < n)
        return 0;
    for (size_t i = 1; i < n; ++i) {
        if ((p[i] & 0xC0) != 0x80)
            return 0;
        c = (c << 6) | (p[i] & 0x3F);
    }
    if (c < min || c > 0x10FFFF || (c >= 0xD800 && c <= 0xDFFF))
        return 0;
    return n;
}

static void add_utf8(luaL_Buffer *b, unsigned c) {
    if (c <= 0x7F) {
        luaL_addchar(b, (char)c);
    } else if (c <= 0x7FF) {
        luaL_addchar(b, (char)(0xC0 | c >> 6));
        luaL_addchar(b, (char)(0x80 | (c & 0x3F)));
    } else if (c <= 0xFFFF) {
        luaL_addchar(b, (char)(0xE0 | c >> 12));
        luaL_addchar(b, (char)(0x80 | (c >> 6 & 0x3F)));
        luaL_addchar(b, (char)(0x80 | (c & 0x3F)));
    } else {
        luaL_addchar(b, (char)(0xF0 | c >> 18));
        luaL_addchar(b, (char)(0x80 | (c >> 12 & 0x3F)));
        luaL_addchar(b, (char)(0x80 | (c >> 6 & 0x3F)));
        luaL_addchar(b, (char)(0x80 | (c & 0x3F)));
    }
}

/* Four hex digits at p, or -1. */
static long hex4(const char *p, const char *end) {
    if (end - p < 4)
        return -1;
    long v = 0;
    for (int i = 0; i < 4; ++i) {
        char c = p[i];
        int digit = c >= '0' && c <= '9' ? c - '0' : (c | 0x20) >= 'a' && (c | 0x20) <= 'f' ? (c | 0x20) - 'a' + 10 : -1;
        if (digit < 0)
            return -1;
        v = v * 16 + digit;
    }
    return v;
}

static int decode_string(Decoder *d) {
    luaL_Buffer b;
    luaL_buffinit(d->L, &b);
    ++d->p; /* the opening quote */
    for (;;) {
        if (d->p >= d->end)
            return failed(d, d->p, NULL);
        unsigned char c = (unsigned char)*d->p;
        if (c == '"') {
            ++d->p;
            luaL_pushresult(&b);
            return 1;
        }
        if (c < 0x20)
            return failed(d, d->p, NULL);
        if (c == '\\') {
            const char *escape = d->p + 1;
            if (escape >= d->end)
                return failed(d, escape, NULL);
            d->p += 2;
            switch (*escape) {
            case '"': luaL_addchar(&b, '"'); break;
            case '\\': luaL_addchar(&b, '\\'); break;
            case '/': luaL_addchar(&b, '/'); break;
            case 'b': luaL_addchar(&b, '\b'); break;
            case 'f': luaL_addchar(&b, '\f'); break;
            case 'n': luaL_addchar(&b, '\n'); break;
            case 'r': luaL_addchar(&b, '\r'); break;
            case 't': luaL_addchar(&b, '\t'); break;
            case 'u': {
                long u = hex4(d->p, d->end);
                if (u < 0)
                    return failed(d, d->p, "invalid \\u escape");
                d->p += 4;
                if (u >= 0xD800 && u <= 0xDBFF && d->end - d->p >= 6 && d->p[0] == '\\' && d->p[1] == 'u') {
                    long low = hex4(d->p + 2, d->end);
                    if (low >= 0xDC00 && low <= 0xDFFF) {
                        u = 0x10000 + ((u - 0xD800) << 10) + (low - 0xDC00);
                        d->p += 6;
                    }
                }
                /* A lone surrogate cannot be UTF-8: U+FFFD. */
                add_utf8(&b, u >= 0xD800 && u <= 0xDFFF ? 0xFFFD : (unsigned)u);
                break;
            }
            default:
                return failed(d, escape, NULL);
            }
            continue;
        }
        size_t n = utf8_length((const unsigned char *)d->p, (const unsigned char *)d->end);
        if (n == 0)
            return failed(d, d->p, NULL);
        luaL_addlstring(&b, d->p, n);
        d->p += n;
    }
}

static int is_digit(const Decoder *d, const char *p) {
    return p < d->end && *p >= '0' && *p <= '9';
}

static int decode_number(Decoder *d) {
    const char *start = d->p, *p = d->p;
    int negative = 0, integer = 1;
    if (*p == '-')
        negative = 1, ++p;
    if (!is_digit(d, p))
        return failed(d, p, NULL);
    if (*p == '0') {
        ++p;
    } else {
        while (is_digit(d, p))
            ++p;
    }
    const char *digits_end = p;
    if (p < d->end && *p == '.') {
        integer = 0, ++p;
        if (!is_digit(d, p))
            return failed(d, p, NULL);
        while (is_digit(d, p))
            ++p;
    }
    if (p < d->end && (*p == 'e' || *p == 'E')) {
        integer = 0, ++p;
        if (p < d->end && (*p == '+' || *p == '-'))
            ++p;
        if (!is_digit(d, p))
            return failed(d, p, NULL);
        while (is_digit(d, p))
            ++p;
    }
    d->p = p;
    if (integer) {
        uint64_t magnitude = 0;
        int overflow = 0;
        for (const char *q = start + negative; q < digits_end; ++q) {
            unsigned digit = (unsigned)(*q - '0');
            if (magnitude > (UINT64_MAX - digit) / 10)
                overflow = 1;
            else
                magnitude = magnitude * 10 + digit;
        }
        if (!overflow && magnitude <= (UINT64_C(1) << 53)) {
            lua_Number x = (lua_Number)magnitude;
            lua_pushnumber(d->L, negative ? -x : x);
            return 1;
        }
        if (d->int64 && !overflow && magnitude <= (uint64_t)INT64_MAX + (uint64_t)negative) {
            luna_int64_push(d->L, negative ? 0 - magnitude : magnitude, 0);
            return 1;
        }
    }
    /* The grammar was checked: strtod reads exactly this number (the text is
     * a Lua string, terminated after `end`). */
    lua_pushnumber(d->L, (lua_Number)strtod(start, NULL));
    return 1;
}

static int decode_literal(Decoder *d, const char *word, size_t n) {
    if ((size_t)(d->end - d->p) < n || memcmp(d->p, word, n) != 0) {
        /* the first byte that differs */
        const char *p = d->p;
        while (p < d->end && (size_t)(p - d->p) < n && *p == word[p - d->p])
            ++p;
        return failed(d, p, NULL);
    }
    d->p += n;
    return 1;
}

static int decode_array(Decoder *d) {
    lua_State *L = d->L;
    ++d->p;
    lua_newtable(L);
    lua_pushvalue(L, ARRAY_MT);
    lua_setmetatable(L, -2);
    if (!skip(d))
        return 0;
    if (d->p < d->end && *d->p == ']') {
        ++d->p;
        return 1;
    }
    for (int n = 1;; ++n) {
        if (!decode_value(d))
            return 0;
        lua_rawseti(L, -2, n);
        if (!skip(d))
            return 0;
        if (d->p < d->end && *d->p == ',') {
            ++d->p;
            if (!skip(d))
                return 0;
            if (d->comments && d->p < d->end && *d->p == ']') {
                ++d->p;
                return 1;
            }
        } else if (d->p < d->end && *d->p == ']') {
            ++d->p;
            return 1;
        } else {
            return failed(d, d->p, NULL);
        }
    }
}

static int decode_object(Decoder *d) {
    lua_State *L = d->L;
    ++d->p;
    lua_newtable(L);
    if (!skip(d))
        return 0;
    if (d->p < d->end && *d->p == '}') {
        ++d->p;
        return 1;
    }
    for (;;) {
        if (d->p >= d->end || *d->p != '"')
            return failed(d, d->p, NULL);
        if (!decode_string(d) || !skip(d))
            return 0;
        if (d->p >= d->end || *d->p != ':')
            return failed(d, d->p, NULL);
        ++d->p;
        if (!skip(d) || !decode_value(d))
            return 0;
        lua_rawset(L, -3);
        if (!skip(d))
            return 0;
        if (d->p < d->end && *d->p == ',') {
            ++d->p;
            if (!skip(d))
                return 0;
            if (d->comments && d->p < d->end && *d->p == '}') {
                ++d->p;
                return 1;
            }
        } else if (d->p < d->end && *d->p == '}') {
            ++d->p;
            return 1;
        } else {
            return failed(d, d->p, NULL);
        }
    }
}

static int decode_value(Decoder *d) {
    if (d->p >= d->end)
        return failed(d, d->p, NULL);
    if (++d->depth > MAX_DEPTH)
        return failed(d, d->p, "nesting deeper than 1000 levels");
    luaL_checkstack(d->L, 6, "json.decode");
    int ok;
    switch (*d->p) {
    case '{': ok = decode_object(d); break;
    case '[': ok = decode_array(d); break;
    case '"': ok = decode_string(d); break;
    case 't':
        ok = decode_literal(d, "true", 4);
        if (ok) lua_pushboolean(d->L, 1);
        break;
    case 'f':
        ok = decode_literal(d, "false", 5);
        if (ok) lua_pushboolean(d->L, 0);
        break;
    case 'n':
        ok = decode_literal(d, "null", 4);
        if (ok) lua_pushvalue(d->L, NULL_SENTINEL);
        break;
    default:
        ok = (*d->p == '-' || (*d->p >= '0' && *d->p <= '9')) ? decode_number(d) : failed(d, d->p, NULL);
    }
    --d->depth;
    return ok;
}

/* nil, "json.decode: line L, column C: <what>", "invalid" */
static int fail_at(lua_State *L, const char *text, size_t size, const char *at, const char *what) {
    int line = 1, column = 1;
    for (const char *p = text; p < at; ++p) {
        if (*p == '\n') {
            ++line;
            column = 1;
        } else {
            ++column;
        }
    }
    if (what)
        return luna_std_fail(L, "json.decode", "invalid", "line %d, column %d: %s", line, column, what);
    if ((size_t)(at - text) >= size)
        return luna_std_fail(L, "json.decode", "invalid", "line %d, column %d: unexpected end of text", line, column);
    if (*at >= 0x20 && *at < 0x7f)
        return luna_std_fail(L, "json.decode", "invalid", "line %d, column %d: unexpected character '%c'", line,
                             column, *at);
    /* lua_pushfstring has no %x. */
    char hex[3];
    snprintf(hex, sizeof(hex), "%02x", (unsigned)(unsigned char)*at);
    return luna_std_fail(L, "json.decode", "invalid", "line %d, column %d: unexpected byte 0x%s", line, column, hex);
}

/* decode(text, comments, int64) -> value | nil, error, "invalid" */
static int json_decode(lua_State *L) {
    size_t size;
    const char *text = luaL_checklstring(L, 1, &size);
    Decoder d = {L, text, text, text + size, lua_toboolean(L, 2), lua_isnoneornil(L, 3) || lua_toboolean(L, 3), 0,
                 NULL, NULL};
    lua_settop(L, 3);
    if (!skip(&d) || !decode_value(&d) || !skip(&d))
        return fail_at(L, text, size, d.error_at, d.what);
    if (d.p != d.end)
        return fail_at(L, text, size, d.p, NULL);
    return 1;
}

/* --- json.array, json.null -------------------------------------------------- */

/* json.array(t?) -> t marked as an array */
static int json_array(lua_State *L) {
    if (lua_isnoneornil(L, 1)) {
        lua_settop(L, 0);
        lua_newtable(L);
    } else {
        luaL_checktype(L, 1, LUA_TTABLE);
        lua_settop(L, 1);
    }
    if (lua_getmetatable(L, 1)) {
        if (!lua_rawequal(L, -1, ARRAY_MT))
            return luaL_error(L, "json.array: the table already has a metatable");
        lua_pop(L, 1);
    }
    lua_pushvalue(L, ARRAY_MT);
    lua_setmetatable(L, 1);
    return 1;
}

static int null_tostring(lua_State *L) {
    lua_pushliteral(L, "json.null");
    return 1;
}

int luaopen_std_json_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"encode", json_encode},
        {"decode", json_decode},
        {"array", json_array},
        {NULL, NULL},
    };
    lua_newtable(L); /* module */

    lua_newuserdata(L, 0); /* json.null */
    lua_newtable(L);
    lua_pushcfunction(L, null_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_setmetatable(L, -2);
    lua_pushvalue(L, -1);
    lua_setfield(L, -3, "null");

    lua_newtable(L); /* metatable of arrays */

    for (const luaL_Reg *f = functions; f->name; ++f) {
        lua_pushvalue(L, -2);
        lua_pushvalue(L, -2);
        lua_pushcclosure(L, f->func, 2);
        lua_setfield(L, -4, f->name);
    }
    lua_pop(L, 2);
    return 1;
}
