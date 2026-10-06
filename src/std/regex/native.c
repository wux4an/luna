/*
 *  ________________________________________
 * / luna/src/std/regex/native.c            \
 * |                                        |
 * | @std.regex core: PCRE2's 8-bit library |
 * | and JIT, matches as Lua tables         |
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

#include "std/errors.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

#include "pcre2.h"

#include <string.h>

#define META "std.regex.code"

/* exec's flags: an empty match is being retried at the same position
 * (it must not be empty again, and must start there), and the subject
 * was already checked for valid UTF-8 by an earlier call. */
#define EXEC_RETRY 1
#define EXEC_CHECKED 2

/* A compiled pattern with what matching it needs, made once: its match
 * data (the offsets), a match context (the limit) and the JIT's stack. Its
 * environment table holds the names of its named groups ({[n] = name}). */
typedef struct {
    pcre2_code *code;
    pcre2_match_data *data;
    pcre2_match_context *context;
    pcre2_jit_stack *stack;
    uint32_t groups;
} Regex;

static Regex *check_regex(lua_State *L, int index) {
    Regex *re = luaL_checkudata(L, index, META);
    if (!re->code)
        luaL_error(L, "regex: the pattern was freed");
    return re;
}

static int regex_gc(lua_State *L) {
    Regex *re = luaL_checkudata(L, 1, META);
    if (re->stack)
        pcre2_jit_stack_free(re->stack);
    if (re->context)
        pcre2_match_context_free(re->context);
    if (re->data)
        pcre2_match_data_free(re->data);
    if (re->code)
        pcre2_code_free(re->code);
    memset(re, 0, sizeof *re);
    return 0;
}

/* compile(pattern, flags, jit, match_limit) -> code | nil, message,
 * "invalid". flags: a sum of FLAGS' values; match_limit: 0 for PCRE2's. */
static int c_compile(lua_State *L) {
    size_t length;
    const char *pattern = luaL_checklstring(L, 1, &length);
    uint32_t flags = (uint32_t)luaL_checknumber(L, 2);
    int jit = lua_toboolean(L, 3);
    lua_Number limit = luaL_optnumber(L, 4, 0);

    Regex *re = lua_newuserdata(L, sizeof *re);
    memset(re, 0, sizeof *re);
    luaL_getmetatable(L, META);
    lua_setmetatable(L, -2);

    int error;
    PCRE2_SIZE offset;
    re->code = pcre2_compile((PCRE2_SPTR)pattern, length, PCRE2_UTF | flags, &error, &offset, NULL);
    if (!re->code) {
        PCRE2_UCHAR message[256];
        pcre2_get_error_message(error, message, sizeof message);
        return luna_std_fail(L, "regex.compile", "invalid", "%s at position %d", (const char *)message,
                             (int)offset + 1);
    }
    /* The JIT is an optimization: a pattern it cannot compile (or a CPU
     * without support) is matched by the interpreter. */
    int jitted = jit && pcre2_jit_compile(re->code, PCRE2_JIT_COMPLETE) == 0;
    if (jitted)
        re->stack = pcre2_jit_stack_create(32 * 1024, 1024 * 1024, NULL);
    re->data = pcre2_match_data_create_from_pattern(re->code, NULL);
    re->context = pcre2_match_context_create(NULL);
    if (!re->data || !re->context || (jitted && !re->stack))
        return luaL_error(L, "regex.compile: out of memory");
    if (re->stack)
        pcre2_jit_stack_assign(re->context, NULL, re->stack);
    if (limit > 0)
        pcre2_set_match_limit(re->context, (uint32_t)limit);
    pcre2_pattern_info(re->code, PCRE2_INFO_CAPTURECOUNT, &re->groups);

    /* The named groups, from PCRE2's name table: each entry is the group
     * number (two bytes, big endian) and the name, NUL-terminated. */
    uint32_t count, size;
    PCRE2_SPTR table;
    pcre2_pattern_info(re->code, PCRE2_INFO_NAMECOUNT, &count);
    pcre2_pattern_info(re->code, PCRE2_INFO_NAMEENTRYSIZE, &size);
    pcre2_pattern_info(re->code, PCRE2_INFO_NAMETABLE, &table);
    lua_createtable(L, 0, (int)count);
    for (uint32_t i = 0; i < count; ++i) {
        PCRE2_SPTR entry = table + (size_t)i * size;
        lua_pushstring(L, (const char *)entry + 2);
        lua_rawseti(L, -2, entry[0] << 8 | entry[1]);
    }
    lua_setfenv(L, -2);
    return 1;
}

/* groups(code) -> number of capture groups, {[n] = name} */
static int c_groups(lua_State *L) {
    Regex *re = check_regex(L, 1);
    lua_pushinteger(L, (lua_Integer)re->groups);
    lua_getfenv(L, 1);
    return 2;
}

/* exec(code, subject, init, flags) -> match | false | nil, message, code.
 * init is 1-based. A match: [0] the whole match, [1..n] the groups (false
 * when a group did not take part), named groups by name, start and stop
 * (the whole match's 1-based inclusive byte positions). */
static int c_exec(lua_State *L) {
    Regex *re = check_regex(L, 1);
    size_t length;
    const char *subject = luaL_checklstring(L, 2, &length);
    lua_Integer init = luaL_checkinteger(L, 3);
    int flags = (int)luaL_optinteger(L, 4, 0);
    if (init < 1 || (size_t)init > length + 1) {
        lua_pushboolean(L, 0);
        return 1;
    }
    uint32_t options = 0;
    if (flags & EXEC_RETRY)
        options |= PCRE2_NOTEMPTY_ATSTART | PCRE2_ANCHORED;
    if (flags & EXEC_CHECKED)
        options |= PCRE2_NO_UTF_CHECK;
    int rc = pcre2_match(re->code, (PCRE2_SPTR)subject, length, (PCRE2_SIZE)init - 1, options, re->data,
                         re->context);
    if (rc == PCRE2_ERROR_NOMATCH) {
        lua_pushboolean(L, 0);
        return 1;
    }
    if (rc < 0) {
        PCRE2_UCHAR message[256];
        pcre2_get_error_message(rc, message, sizeof message);
        switch (rc) {
        case PCRE2_ERROR_MATCHLIMIT:
        case PCRE2_ERROR_DEPTHLIMIT:
        case PCRE2_ERROR_HEAPLIMIT:
        case PCRE2_ERROR_JIT_STACKLIMIT:
            return luna_std_fail(L, "regex", "limit", "%s", (const char *)message);
        case PCRE2_ERROR_BADUTFOFFSET:
            return luna_std_fail(L, "regex", "invalid", "%s (position %d)", (const char *)message, (int)init);
        default:
            if (rc <= PCRE2_ERROR_UTF8_ERR1 && rc >= PCRE2_ERROR_UTF8_ERR21)
                return luna_std_fail(L, "regex", "invalid", "%s at position %d", (const char *)message,
                                     (int)pcre2_get_startchar(re->data) + 1);
            return luaL_error(L, "regex: %s", (const char *)message);
        }
    }

    PCRE2_SIZE *ovector = pcre2_get_ovector_pointer(re->data);
    lua_createtable(L, (int)re->groups, 2);
    for (uint32_t i = 0; i <= re->groups; ++i) {
        /* Groups past rc did not take part (rc is the highest set + 1). */
        if ((int)i < rc && ovector[2 * i] != PCRE2_UNSET)
            lua_pushlstring(L, subject + ovector[2 * i], ovector[2 * i + 1] - ovector[2 * i]);
        else
            lua_pushboolean(L, 0);
        lua_rawseti(L, -2, (int)i);
    }
    /* Named groups; with duplicate names ((?J)), the one that matched. */
    lua_getfenv(L, 1);
    lua_pushnil(L);
    while (lua_next(L, -2)) {
        lua_pushvalue(L, -1);
        lua_rawget(L, -5);
        int set = lua_toboolean(L, -1);
        lua_pop(L, 1);
        if (!set) {
            lua_rawgeti(L, -4, (int)lua_tointeger(L, -2));
            lua_rawset(L, -5);
        } else {
            lua_pop(L, 1);
        }
    }
    lua_pop(L, 1);
    lua_pushinteger(L, (lua_Integer)ovector[0] + 1);
    lua_setfield(L, -2, "start");
    lua_pushinteger(L, (lua_Integer)ovector[1]);
    lua_setfield(L, -2, "stop");
    return 1;
}

/* jit(code) -> whether the pattern was compiled by the JIT */
static int c_jit(lua_State *L) {
    Regex *re = check_regex(L, 1);
    size_t size = 0;
    pcre2_pattern_info(re->code, PCRE2_INFO_JITSIZE, &size);
    lua_pushboolean(L, size > 0);
    return 1;
}

int luaopen_std_regex_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"compile", c_compile},
        {"exec", c_exec},
        {"groups", c_groups},
        {"jit", c_jit},
        {NULL, NULL},
    };
    luaL_newmetatable(L, META);
    lua_pushcfunction(L, regex_gc);
    lua_setfield(L, -2, "__gc");
    lua_pop(L, 1);

    lua_newtable(L);
    luaL_register(L, NULL, functions);
    lua_createtable(L, 0, 6);
    static const struct {
        const char *name;
        uint32_t flag;
    } flags[] = {
        {"caseless", PCRE2_CASELESS}, {"multiline", PCRE2_MULTILINE}, {"dotall", PCRE2_DOTALL},
        {"extended", PCRE2_EXTENDED}, {"ucp", PCRE2_UCP},             {"anchored", PCRE2_ANCHORED},
    };
    for (size_t i = 0; i < sizeof flags / sizeof flags[0]; ++i) {
        lua_pushnumber(L, flags[i].flag);
        lua_setfield(L, -2, flags[i].name);
    }
    lua_setfield(L, -2, "FLAGS");
    lua_pushinteger(L, EXEC_RETRY);
    lua_setfield(L, -2, "RETRY");
    lua_pushinteger(L, EXEC_CHECKED);
    lua_setfield(L, -2, "CHECKED");
    lua_pushfstring(L, "%d.%d", PCRE2_MAJOR, PCRE2_MINOR);
    lua_setfield(L, -2, "pcre2_version");
    return 1;
}
