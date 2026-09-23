/*
 *  ________________________________________
 * / luna/src/core/compiler.c               \
 * |                                        |
 * | luna.internal: native helpers for luna |
 * | build                                  |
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

#include "core/compiler.h"

#include "core/embedded.h"

#include "lauxlib.h"

/* Internal headers of Lua 5.1.5: used only here, to walk the compiled
 * function (Proto) and find the requires. lstate.h defines GCObject,
 * which the svalue macro needs (clangd marks it as unused). */
#include "lobject.h"
#include "lopcodes.h"
#include "lstate.h"

#include <string.h>

static const char *string_constant(const Proto *p, int index) {
    const TValue *k = &p->k[index];
    return ttisstring(k) ? svalue(k) : NULL;
}

/* A literal require always compiles to
 *   GETGLOBAL A "require" ; LOADK A+1 "<m>" ; CALL|TAILCALL A 2
 * (require "m", require 'm', require [[m]] and require("m") are identical).
 * Returns the module name, or NULL if the use is not static. */
static const char *literal_argument(const Proto *p, int pc) {
    if (pc + 2 >= p->sizecode)
        return NULL;
    int a = GETARG_A(p->code[pc]);
    Instruction load = p->code[pc + 1];
    Instruction call = p->code[pc + 2];
    if (GET_OPCODE(load) != OP_LOADK || GETARG_A(load) != a + 1)
        return NULL;
    OpCode op = GET_OPCODE(call);
    if ((op != OP_CALL && op != OP_TAILCALL) || GETARG_A(call) != a || GETARG_B(call) != 2)
        return NULL;
    return string_constant(p, GETARG_Bx(load));
}

static void append(lua_State *L, int list, const char *name, int line) {
    lua_createtable(L, 0, 2);
    if (name) {
        lua_pushstring(L, name);
        lua_setfield(L, -2, "name");
    }
    lua_pushinteger(L, line);
    lua_setfield(L, -2, "line");
    lua_rawseti(L, list, (int)lua_objlen(L, list) + 1);
}

/* Every read of the global `require` is either a literal require or a
 * dynamic use (require(x), pcall(require, ...), local r = require). */
static void scan(lua_State *L, const Proto *p, int requires, int dynamic) {
    for (int pc = 0; pc < p->sizecode; ++pc) {
        Instruction i = p->code[pc];
        if (GET_OPCODE(i) != OP_GETGLOBAL)
            continue;
        const char *global = string_constant(p, GETARG_Bx(i));
        if (!global || strcmp(global, "require") != 0)
            continue;
        int line = p->lineinfo ? p->lineinfo[pc] : 0;
        const char *name = literal_argument(p, pc);
        append(L, name ? requires : dynamic, name, line);
    }
    for (int j = 0; j < p->sizep; ++j)
        scan(L, p->p[j], requires, dynamic);
}

static int write_chunk(lua_State *L, const void *data, size_t size, void *buffer) {
    (void)L;
    luaL_addlstring((luaL_Buffer *)buffer, (const char *)data, size);
    return 0;
}

/* compile(source, chunkname) -> {bytecode, requires, dynamic} | nil, error
 * The bytecode keeps the debug information (lines and names) so that
 * tracebacks from binaries are useful. */
static int compile(lua_State *L) {
    size_t size;
    const char *source = luaL_checklstring(L, 1, &size);
    const char *chunkname = luaL_checkstring(L, 2);
    if (luaL_loadbuffer(L, source, size, chunkname) != 0) {
        lua_pushnil(L);
        lua_insert(L, -2);
        return 2;
    }
    int function = lua_gettop(L);

    lua_createtable(L, 0, 3);
    int result = lua_gettop(L);

    lua_pushvalue(L, function);
    luaL_Buffer buffer;
    luaL_buffinit(L, &buffer);
    lua_dump(L, write_chunk, &buffer);
    luaL_pushresult(&buffer);
    lua_setfield(L, result, "bytecode");
    lua_pop(L, 1);

    lua_newtable(L);
    int requires = lua_gettop(L);
    lua_newtable(L);
    int dynamic = lua_gettop(L);
    const Closure *closure = (const Closure *)lua_topointer(L, function);
    scan(L, closure->l.p, requires, dynamic);
    lua_setfield(L, result, "dynamic");
    lua_setfield(L, result, "requires");
    return 1;
}

/* Host triple, fixed when luna is compiled: the bytecode luna generates is
 * this machine's. */
#if defined(__x86_64__)
#define LUNA_HOST_ARCH "x86_64"
#elif defined(__aarch64__)
#define LUNA_HOST_ARCH "aarch64"
#elif defined(__riscv) && __riscv_xlen == 64
#define LUNA_HOST_ARCH "riscv64"
#else
#error "unsupported host architecture"
#endif

static int host_triple(lua_State *L) {
    lua_pushliteral(L, LUNA_HOST_ARCH "-unknown-linux-musl");
    return 1;
}

static int luaopen_luna_internal(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"compile", compile},
        {"host_triple", host_triple},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}

static const struct luna_embedded_lua *find_embedded(const char *name) {
    for (const struct luna_embedded_lua *m = luna_embedded_lua; m->name; ++m) {
        if (strcmp(m->name, name) == 0)
            return m;
    }
    return NULL;
}

int luna_compiler_load(lua_State *L, const char *name) {
    const struct luna_embedded_lua *m = find_embedded(name);
    if (!m) {
        lua_pushfstring(L, "no such embedded module: %s", name);
        return LUA_ERRFILE;
    }
    return luaL_loadbuffer(L, (const char *)m->data, m->size, m->chunkname);
}

/* package.preload loader for an embedded module (name in the upvalue). */
static int require_embedded(lua_State *L) {
    const char *name = lua_tostring(L, lua_upvalueindex(1));
    if (luna_compiler_load(L, name) != 0)
        return lua_error(L);
    lua_pushstring(L, name);
    lua_call(L, 1, 1);
    return 1;
}

void luna_compiler_preload(lua_State *L) {
    lua_getglobal(L, "package");
    lua_getfield(L, -1, "preload");
    lua_pushcfunction(L, luaopen_luna_internal);
    lua_setfield(L, -2, "luna.internal");
    for (const struct luna_embedded_lua *m = luna_embedded_lua; m->name; ++m) {
        lua_pushstring(L, m->name);
        lua_pushcclosure(L, require_embedded, 1);
        lua_setfield(L, -2, m->name);
    }
    lua_pop(L, 2);
}
