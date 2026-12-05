/*
 *  ____________________________________
 * / luna/src/std/async/copy.h          \
 * |                                    |
 * | Values copied between Lua states:  |
 * | async.thread and @std.sandbox      |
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

#ifndef LUNA_STD_ASYNC_COPY_H
#define LUNA_STD_ASYNC_COPY_H

/* How values cross from one Lua state to another (internals/specs/std-async.md,
 * std-sandbox.md): nil, booleans, numbers and strings are copied, tables
 * deeply with their shared and cyclic references kept. Anything else
 * (a function, a userdata, a coroutine) cannot cross: its type's name is
 * returned and nothing is pushed.
 *
 * A module that crosses more types defines LUNA_COPY_OTHER(from, index, to)
 * before including this file: a function that pushes the copy of the value
 * on `to` and returns NULL, or returns the name of the type it cannot copy.
 *
 * Header-only and static, like errors.h: async.thread and @std.sandbox
 * each get their own copy, and a binary that links one has nothing of the
 * other. Only the caller that owns both states at that moment may copy. */

#include "lua.h"

#define LUNA_COPY_MAX_DEPTH 200

/* Copies the value at `index` of `from` onto `to`. `seen` (an index of `to`)
 * maps the tables copied so far (light userdata of `from`'s table -> `to`'s
 * copy), so shared tables and cycles stay so. Returns NULL, or the name of
 * the type that cannot be copied (nothing pushed then). */
static const char *luna_copy_value(lua_State *from, int index, lua_State *to, int seen, int depth) {
    if (!lua_checkstack(from, 4) || !lua_checkstack(to, 4))
        return "value too large";
    index = index < 0 ? lua_gettop(from) + index + 1 : index;
    switch (lua_type(from, index)) {
    case LUA_TNIL:
        lua_pushnil(to);
        return NULL;
    case LUA_TBOOLEAN:
        lua_pushboolean(to, lua_toboolean(from, index));
        return NULL;
    case LUA_TNUMBER:
        lua_pushnumber(to, lua_tonumber(from, index));
        return NULL;
    case LUA_TSTRING: {
        size_t size;
        const char *bytes = lua_tolstring(from, index, &size);
        lua_pushlstring(to, bytes, size);
        return NULL;
    }
    case LUA_TTABLE:
        break;
    default:
#ifdef LUNA_COPY_OTHER
        return LUNA_COPY_OTHER(from, index, to);
#else
        return lua_typename(from, lua_type(from, index));
#endif
    }
    if (depth > LUNA_COPY_MAX_DEPTH)
        return "table nested too deep";
    const void *key = lua_topointer(from, index);
    lua_pushlightuserdata(to, (void *)key);
    lua_rawget(to, seen);
    if (!lua_isnil(to, -1))
        return NULL;
    lua_pop(to, 1);
    lua_newtable(to);
    lua_pushlightuserdata(to, (void *)key);
    lua_pushvalue(to, -2);
    lua_rawset(to, seen);
    lua_pushnil(from);
    while (lua_next(from, index) != 0) {
        const char *bad = luna_copy_value(from, -2, to, seen, depth + 1);
        if (!bad) {
            bad = luna_copy_value(from, -1, to, seen, depth + 1);
            if (bad)
                lua_pop(to, 1); /* the key */
        }
        if (bad) {
            lua_pop(from, 2);
            lua_pop(to, 1); /* the table */
            return bad;
        }
        lua_rawset(to, -3);
        lua_pop(from, 1);
    }
    return NULL;
}

/* Copies `count` values from the top of `from` onto `to`. On failure,
 * nothing is left on `to` and the bad type is returned. */
static const char *luna_copy_values(lua_State *from, int count, lua_State *to) {
    int first = lua_gettop(from) - count + 1;
    lua_newtable(to);
    int seen = lua_gettop(to);
    for (int i = 0; i < count; ++i) {
        const char *bad = luna_copy_value(from, first + i, to, seen, 0);
        if (bad) {
            lua_settop(to, seen - 1);
            return bad;
        }
    }
    lua_remove(to, seen);
    return NULL;
}

#endif
