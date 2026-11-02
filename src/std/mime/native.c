/*
 *  ________________________________________
 * / luna/src/std/mime/native.c             \
 * |                                        |
 * | @std.mime core: lookups in the mime-db |
 * | table                                  |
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

#include <string.h>

/* Generated from mime-db by scripts/xmake/mimedb.lua (gitignored). */
#include "mimedb.h"

/* The core of @std.mime (internals/specs/std-mime.md, @std.mime.native): binary
 * searches in the generated table. mime.lua normalizes names (lowercase,
 * no parameters) before calling. */

static const mimedb_type *find_type(const char *name) {
    size_t lo = 0, hi = sizeof mimedb_types / sizeof mimedb_types[0];
    while (lo < hi) {
        size_t mid = (lo + hi) / 2;
        int c = strcmp(mimedb_types[mid].name, name);
        if (c == 0)
            return &mimedb_types[mid];
        if (c < 0)
            lo = mid + 1;
        else
            hi = mid;
    }
    return NULL;
}

/* core.lookup(ext) -> the type of a lowercase extension, or nil */
static int c_lookup(lua_State *L) {
    const char *ext = luaL_checkstring(L, 1);
    size_t lo = 0, hi = sizeof mimedb_exts / sizeof mimedb_exts[0];
    while (lo < hi) {
        size_t mid = (lo + hi) / 2;
        int c = strcmp(mimedb_exts[mid].ext, ext);
        if (c == 0) {
            lua_pushstring(L, mimedb_types[mimedb_exts[mid].type].name);
            return 1;
        }
        if (c < 0)
            lo = mid + 1;
        else
            hi = mid;
    }
    lua_pushnil(L);
    return 1;
}

/* core.info(type) -> extensions (list), charset, compressible; or nil */
static int c_info(lua_State *L) {
    const mimedb_type *t = find_type(luaL_checkstring(L, 1));
    if (!t) {
        lua_pushnil(L);
        return 1;
    }
    lua_createtable(L, t->count, 0);
    for (unsigned i = 0; i < t->count; ++i) {
        lua_pushstring(L, mimedb_type_exts[t->first + i]);
        lua_rawseti(L, -2, (int)i + 1);
    }
    if (t->charset)
        lua_pushstring(L, t->charset);
    else
        lua_pushnil(L);
    if (t->compressible < 0)
        lua_pushnil(L);
    else
        lua_pushboolean(L, t->compressible);
    return 3;
}

int luaopen_std_mime_native(lua_State *L) {
    static const luaL_Reg functions[] = {{"lookup", c_lookup}, {"info", c_info}, {NULL, NULL}};
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    lua_pushliteral(L, MIMEDB_VERSION);
    lua_setfield(L, -2, "version");
    return 1;
}
