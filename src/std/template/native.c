/*
 *  _________________________________________
 * / luna/src/std/template/native.c          \
 * |                                         |
 * | @std.template core: the global names of |
 * | a compiled template                     |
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

#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

/* Lua 5.1.5 internals: Proto, opcodes; lstate.h is needed by svalue. */
#include "lobject.h"
#include "lopcodes.h"
#include "lstate.h"

/* Appends {name, line, set} for every GETGLOBAL and SETGLOBAL of p and of
 * the functions defined in it, in code order. */
static void scan(lua_State *L, const Proto *p, int list) {
    for (int pc = 0; pc < p->sizecode; ++pc) {
        Instruction i = p->code[pc];
        OpCode op = GET_OPCODE(i);
        if (op != OP_GETGLOBAL && op != OP_SETGLOBAL)
            continue;
        const TValue *k = &p->k[GETARG_Bx(i)];
        if (!ttisstring(k))
            continue;
        lua_createtable(L, 0, 3);
        lua_pushstring(L, svalue(k));
        lua_setfield(L, -2, "name");
        lua_pushinteger(L, p->lineinfo ? p->lineinfo[pc] : 0);
        lua_setfield(L, -2, "line");
        lua_pushboolean(L, op == OP_SETGLOBAL);
        lua_setfield(L, -2, "set");
        lua_rawseti(L, list, (int)lua_objlen(L, list) + 1);
    }
    for (int j = 0; j < p->sizep; ++j)
        scan(L, p->p[j], list);
}

/* globals(fn) -> {{name, line, set}, ...}: the global names a Lua function
 * reads (set = false) and writes (set = true), with their lines. */
static int c_globals(lua_State *L) {
    luaL_checktype(L, 1, LUA_TFUNCTION);
    if (lua_iscfunction(L, 1))
        return luaL_argerror(L, 1, "Lua function expected");
    const Closure *closure = (const Closure *)lua_topointer(L, 1);
    lua_newtable(L);
    scan(L, closure->l.p, lua_gettop(L));
    return 1;
}

int luaopen_std_template_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"globals", c_globals},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
