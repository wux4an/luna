/*
 *  ____________________________________
 * / luna/src/std/toml/native.c         \
 * |                                    |
 * | @std.toml: TOML decoding (tomlc17) |
 * |                                    |
 * | License: MPL 2.0                   |
 * |                                    |
 * \ Copyright (c) 2026 wux4an          /
 *  ------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "deps/tomlc17/tomlc17.h"

#include "lauxlib.h"

#include <stdio.h>
#include <string.h>

#define ARRAY_MT lua_upvalueindex(1) /* metatable that marks arrays */

/* Integers Lua 5.1 numbers (doubles) keep exactly. */
#define MAX_EXACT_INTEGER 9007199254740992LL /* 2^53 */

/* The parse result in a userdata with __gc: a Lua error in the middle of the
 * conversion (out of memory) still frees it. */
typedef struct {
    toml_result_t result;
    int parsed;
} Doc;

static int doc_gc(lua_State *L) {
    Doc *doc = (Doc *)lua_touserdata(L, 1);
    if (doc->parsed)
        toml_free(doc->result);
    doc->parsed = 0;
    return 0;
}

/* Conversion error: set once, reported by decode. */
typedef struct {
    char message[256];
    int failed;
} Status;

static void push_timestamp(lua_State *L, const toml_datum_t *d) {
    char buffer[64];
    char *p = buffer;
    size_t left = sizeof(buffer);
    int n;
    if (d->type == TOML_DATE || d->type == TOML_DATETIME || d->type == TOML_DATETIMETZ) {
        n = snprintf(p, left, "%04d-%02d-%02d", d->u.ts.year, d->u.ts.month, d->u.ts.day);
        p += n, left -= (size_t)n;
        if (d->type != TOML_DATE)
            *p++ = 'T', --left;
    }
    if (d->type != TOML_DATE) {
        n = snprintf(p, left, "%02d:%02d:%02d", d->u.ts.hour, d->u.ts.minute, d->u.ts.second);
        p += n, left -= (size_t)n;
        if (d->u.ts.usec) {
            n = snprintf(p, left, ".%06d", (int)d->u.ts.usec);
            p += n, left -= (size_t)n;
        }
    }
    if (d->type == TOML_DATETIMETZ) {
        int tz = d->u.ts.tz;
        if (tz == 0)
            snprintf(p, left, "Z");
        else
            snprintf(p, left, "%c%02d:%02d", tz < 0 ? '-' : '+', (tz < 0 ? -tz : tz) / 60, (tz < 0 ? -tz : tz) % 60);
    }
    lua_pushstring(L, buffer);
}

/* Pushes the Lua value of d; `key` names it in error messages. */
static void convert(lua_State *L, const toml_datum_t *d, const char *key, int key_len, Status *status) {
    luaL_checkstack(L, 4, "toml.decode: document too deep");
    switch (d->type) {
    case TOML_STRING:
        lua_pushlstring(L, d->u.str.ptr, (size_t)d->u.str.len);
        break;
    case TOML_INT64:
        if (d->u.int64 > MAX_EXACT_INTEGER || d->u.int64 < -MAX_EXACT_INTEGER) {
            if (!status->failed)
                snprintf(status->message, sizeof(status->message),
                         "line %d: %.*s: integer out of the range Lua numbers keep exactly", d->lineno, key_len, key);
            status->failed = 1;
        }
        lua_pushnumber(L, (lua_Number)d->u.int64);
        break;
    case TOML_FP64:
        lua_pushnumber(L, (lua_Number)d->u.fp64);
        break;
    case TOML_BOOLEAN:
        lua_pushboolean(L, d->u.boolean);
        break;
    case TOML_DATE:
    case TOML_TIME:
    case TOML_DATETIME:
    case TOML_DATETIMETZ:
        push_timestamp(L, d);
        break;
    case TOML_ARRAY:
        lua_createtable(L, d->u.arr.size, 0);
        for (int i = 0; i < d->u.arr.size; ++i) {
            convert(L, &d->u.arr.elem[i], key, key_len, status);
            lua_rawseti(L, -2, i + 1);
        }
        lua_pushvalue(L, ARRAY_MT);
        lua_setmetatable(L, -2);
        break;
    case TOML_TABLE:
        lua_createtable(L, 0, d->u.tab.size);
        for (int i = 0; i < d->u.tab.size; ++i) {
            lua_pushlstring(L, d->u.tab.key[i], (size_t)d->u.tab.len[i]);
            convert(L, &d->u.tab.value[i], d->u.tab.key[i], d->u.tab.len[i], status);
            lua_rawset(L, -3);
        }
        break;
    default:
        lua_pushnil(L);
        break;
    }
}

/* toml.decode(text) -> table | nil, "toml.decode: line L: <message>" */
static int toml_decode(lua_State *L) {
    size_t size;
    const char *text = luaL_checklstring(L, 1, &size);
    if (size > 0x7fffffff)
        return luaL_error(L, "toml.decode: document too large");
    Doc *doc = (Doc *)lua_newuserdata(L, sizeof(Doc));
    doc->parsed = 0;
    lua_newtable(L);
    lua_pushcfunction(L, doc_gc);
    lua_setfield(L, -2, "__gc");
    lua_setmetatable(L, -2);

    doc->result = toml_parse(text, (int)size);
    doc->parsed = 1;
    if (!doc->result.ok) {
        /* tomlc17 writes "(line N) message". */
        int line;
        const char *message = doc->result.errmsg;
        int consumed = 0;
        lua_pushnil(L);
        if (sscanf(message, "(line %d) %n", &line, &consumed) == 1 && consumed > 0)
            lua_pushfstring(L, "toml.decode: line %d: %s", line, message + consumed);
        else
            lua_pushfstring(L, "toml.decode: %s", message);
        return 2;
    }
    Status status = {{0}, 0};
    convert(L, &doc->result.toptab, "", 0, &status);
    if (status.failed) {
        lua_pushnil(L);
        lua_pushfstring(L, "toml.decode: %s", status.message);
        return 2;
    }
    return 1;
}

int luaopen_std_toml(lua_State *L) {
    /* Strict: invalid UTF-8 is an error, as TOML requires. */
    toml_option_t option = toml_default_option();
    option.check_utf8 = true;
    toml_set_option(option);

    lua_newtable(L); /* module */
    lua_newtable(L); /* metatable of arrays */
    lua_pushvalue(L, -1);
    lua_setfield(L, -3, "array");
    lua_pushcclosure(L, toml_decode, 1);
    lua_setfield(L, -2, "decode");
    return 1;
}
