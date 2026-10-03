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
#include <stdio.h>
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

/* --- decode ---------------------------------------------------------------- */

static void decode_value(lua_State *L, const cJSON *node) {
    luaL_checkstack(L, 4, "json.decode: nesting too deep");
    if (cJSON_IsNull(node)) {
        lua_pushvalue(L, NULL_SENTINEL);
    } else if (cJSON_IsBool(node)) {
        lua_pushboolean(L, cJSON_IsTrue(node));
    } else if (cJSON_IsNumber(node)) {
        lua_pushnumber(L, (lua_Number)node->valuedouble);
    } else if (cJSON_IsString(node)) {
        lua_pushstring(L, node->valuestring);
    } else if (cJSON_IsArray(node)) {
        lua_createtable(L, cJSON_GetArraySize(node), 0);
        int i = 0;
        for (const cJSON *item = node->child; item; item = item->next) {
            decode_value(L, item);
            lua_rawseti(L, -2, ++i);
        }
        lua_pushvalue(L, ARRAY_MT);
        lua_setmetatable(L, -2);
    } else {
        lua_newtable(L);
        for (const cJSON *item = node->child; item; item = item->next) {
            decode_value(L, item);
            lua_setfield(L, -2, item->string);
        }
    }
}

/* nil, "json.decode: line L, column C: <what is at `at`>", "invalid" */
static int fail_at(lua_State *L, const char *text, size_t size, const char *at) {
    int line = 1, column = 1;
    for (const char *p = text; p < at; ++p) {
        if (*p == '\n') {
            ++line;
            column = 1;
        } else {
            ++column;
        }
    }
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

/* json.decode(text) -> value | nil, error, "invalid" */
static int json_decode(lua_State *L) {
    size_t size;
    const char *text = luaL_checklstring(L, 1, &size);
    /* A control character is never valid unescaped in JSON; the only
     * whitespace is space, \t, \n and \r. cJSON skips every byte <= 32
     * as whitespace, so they are rejected before it sees them. */
    for (size_t i = 0; i < size; ++i) {
        unsigned char c = (unsigned char)text[i];
        if (c < 0x20 && c != '\t' && c != '\n' && c != '\r')
            return fail_at(L, text, size, text + i);
    }
    Tree *tree = new_tree(L);
    const char *end = NULL;
    tree->root = cJSON_ParseWithLengthOpts(text, size + 1, &end, 1);
    if (!tree->root)
        return fail_at(L, text, size, end ? end : text);
    decode_value(L, tree->root);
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

int luaopen_std_json(lua_State *L) {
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
