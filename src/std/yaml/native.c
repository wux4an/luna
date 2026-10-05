/*
 *  _______________________________________
 * / luna/src/std/yaml/native.c            \
 * |                                       |
 * | @std.yaml core: libyaml events to Lua |
 * | values (YAML 1.2 Core Schema)         |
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

#include "std/errors.h"
#include "std/int64.h"
#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

#include "yaml.h"

#include <math.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_DEPTH 1000
#define TAG_PREFIX "tag:yaml.org,2002:"

/* --- the parser, owned by a userdata so a raised error frees it ---------- */

typedef struct {
    yaml_parser_t parser;
    yaml_event_t event;
    int has_event;
    int ready;
} Parser;

static void parser_free(Parser *p) {
    if (p->has_event) {
        yaml_event_delete(&p->event);
        p->has_event = 0;
    }
    if (p->ready) {
        yaml_parser_delete(&p->parser);
        p->ready = 0;
    }
}

static int parser_gc(lua_State *L) {
    parser_free((Parser *)lua_touserdata(L, 1));
    return 0;
}

typedef struct {
    lua_State *L;
    Parser *p;
    int null;     /* stack index of yaml.null */
    int array;    /* stack index of the metatable of sequences */
    int handler;  /* stack index of the Lua function for other tags */
    int anchors;  /* stack index of the current document's anchors */
    int depth;
    char message[512];
} Decoder;

/* Records "line L, column C: <what>" and returns 0. */
static int fail(Decoder *d, yaml_mark_t mark, const char *fmt, ...) {
    int n = snprintf(d->message, sizeof d->message, "line %d, column %d: ", (int)mark.line + 1,
                     (int)mark.column + 1);
    va_list args;
    va_start(args, fmt);
    vsnprintf(d->message + n, sizeof d->message - (size_t)n, fmt, args);
    va_end(args);
    return 0;
}

static int next(Decoder *d) {
    Parser *p = d->p;
    if (p->has_event) {
        yaml_event_delete(&p->event);
        p->has_event = 0;
    }
    if (!yaml_parser_parse(&p->parser, &p->event)) {
        yaml_parser_t *parser = &p->parser;
        if (parser->error == YAML_MEMORY_ERROR)
            return fail(d, parser->problem_mark, "out of memory");
        if (parser->error == YAML_READER_ERROR)
            return fail(d, parser->problem_mark, "%s (byte %d)",
                        parser->problem ? parser->problem : "invalid input", (int)parser->problem_offset);
        const char *problem = parser->problem ? parser->problem : "invalid YAML";
        if (parser->context)
            return fail(d, parser->problem_mark, "%s (%s)", problem, parser->context);
        return fail(d, parser->problem_mark, "%s", problem);
    }
    p->has_event = 1;
    return 1;
}

/* --- YAML 1.2 Core Schema ------------------------------------------------- */

static int is_null(const char *s, size_t n) {
    return n == 0 || (n == 1 && s[0] == '~') || (n == 4 && (!strcmp(s, "null") || !strcmp(s, "Null") || !strcmp(s, "NULL")));
}

/* 1 for true, 0 for false, -1 for anything else. */
static int boolean(const char *s, size_t n) {
    if (n == 4 && (!strcmp(s, "true") || !strcmp(s, "True") || !strcmp(s, "TRUE")))
        return 1;
    if (n == 5 && (!strcmp(s, "false") || !strcmp(s, "False") || !strcmp(s, "FALSE")))
        return 0;
    return -1;
}

static int digit(char c, int base) {
    int v = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : c >= 'A' && c <= 'F' ? c - 'A' + 10 : 99;
    return v < base ? v : -1;
}

/* [-+]?[0-9]+ | 0o[0-7]+ | 0x[0-9a-fA-F]+: pushes the integer and returns 1.
 * Up to 2^53 a number; up to int64's range an int64; beyond, a float. */
static int push_int(lua_State *L, const char *s, size_t n) {
    size_t i = 0;
    int negative = 0, base = 10;
    if (n > 2 && s[0] == '0' && s[1] == 'o') {
        base = 8, i = 2;
    } else if (n > 2 && s[0] == '0' && s[1] == 'x') {
        base = 16, i = 2;
    } else if (n > 0 && (s[0] == '-' || s[0] == '+')) {
        negative = s[0] == '-', i = 1;
    }
    if (i >= n)
        return 0;
    uint64_t magnitude = 0;
    double approximate = 0;
    int overflow = 0;
    for (; i < n; ++i) {
        int v = digit(s[i], base);
        if (v < 0)
            return 0;
        approximate = approximate * base + v;
        if (magnitude > (UINT64_MAX - (uint64_t)v) / (uint64_t)base)
            overflow = 1;
        else
            magnitude = magnitude * (uint64_t)base + (uint64_t)v;
    }
    if (!overflow && magnitude <= (UINT64_C(1) << 53)) {
        lua_Number x = (lua_Number)magnitude;
        lua_pushnumber(L, negative && magnitude ? -x : x);
    } else if (!overflow && !negative && magnitude <= (uint64_t)INT64_MAX) {
        luna_int64_push(L, magnitude, 0);
    } else if (!overflow && negative && magnitude <= (UINT64_C(1) << 63)) {
        luna_int64_push(L, 0 - magnitude, 0);
    } else if (base == 8) {
        lua_pushnumber(L, approximate);
    } else { /* strtod rounds correctly, also 0x… */
        lua_pushnumber(L, strtod(s, NULL));
    }
    return 1;
}

/* [-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?, [-+]?\.inf, \.nan
 * (and their capitalized forms): pushes the float and returns 1. */
static int push_float(lua_State *L, const char *s, size_t n) {
    size_t i = 0;
    int negative = 0;
    if (n > 0 && (s[0] == '-' || s[0] == '+'))
        negative = s[0] == '-', i = 1;
    const char *rest = s + i;
    if (!strcmp(rest, ".inf") || !strcmp(rest, ".Inf") || !strcmp(rest, ".INF")) {
        lua_pushnumber(L, negative ? -HUGE_VAL : HUGE_VAL);
        return 1;
    }
    if (i == 0 && (!strcmp(s, ".nan") || !strcmp(s, ".NaN") || !strcmp(s, ".NAN"))) {
        lua_pushnumber(L, NAN);
        return 1;
    }
    size_t whole = 0, fraction = 0;
    while (i < n && s[i] >= '0' && s[i] <= '9')
        ++i, ++whole;
    if (i < n && s[i] == '.') {
        ++i;
        while (i < n && s[i] >= '0' && s[i] <= '9')
            ++i, ++fraction;
    }
    if (whole == 0 && fraction == 0)
        return 0;
    if (i < n && (s[i] == 'e' || s[i] == 'E')) {
        ++i;
        if (i < n && (s[i] == '-' || s[i] == '+'))
            ++i;
        size_t exponent = 0;
        while (i < n && s[i] >= '0' && s[i] <= '9')
            ++i, ++exponent;
        if (exponent == 0)
            return 0;
    }
    if (i != n)
        return 0;
    lua_pushnumber(L, strtod(s, NULL));
    return 1;
}

/* A plain scalar without a tag: null, bool, int, float or string. */
static void push_plain(Decoder *d, const char *s, size_t n) {
    lua_State *L = d->L;
    int b;
    if (is_null(s, n))
        lua_pushvalue(L, d->null);
    else if ((b = boolean(s, n)) >= 0)
        lua_pushboolean(L, b);
    else if (!push_int(L, s, n) && !push_float(L, s, n))
        lua_pushlstring(L, s, n);
}

/* "!!x" for the YAML tags, the tag itself for others. */
static void push_tag_name(lua_State *L, const char *tag) {
    size_t prefix = sizeof TAG_PREFIX - 1;
    if (!strncmp(tag, TAG_PREFIX, prefix))
        lua_pushfstring(L, "!!%s", tag + prefix);
    else
        lua_pushstring(L, tag);
}

/* Calls the Lua handler of other tags with (tag, value at the top), which
 * returns true, value or false, message; replaces the top with the value. */
static int apply_handler(Decoder *d, const char *tag, yaml_mark_t mark) {
    lua_State *L = d->L;
    int value = lua_gettop(L);
    lua_pushvalue(L, d->handler);
    push_tag_name(L, tag);
    lua_pushvalue(L, value);
    lua_call(L, 2, 2);
    if (!lua_toboolean(L, -2)) {
        const char *message = lua_tostring(L, -1);
        fail(d, mark, "%s", message ? message : "invalid tagged value");
        lua_pop(L, 3);
        return 0;
    }
    if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        lua_pushvalue(L, d->null);
    }
    lua_replace(L, value);
    lua_pop(L, 1);
    return 1;
}

static int scalar(Decoder *d) {
    lua_State *L = d->L;
    yaml_event_t *e = &d->p->event;
    const char *s = (const char *)e->data.scalar.value;
    size_t n = e->data.scalar.length;
    const char *tag = (const char *)e->data.scalar.tag;
    yaml_mark_t mark = e->start_mark;
    if (!tag) {
        if (e->data.scalar.style == YAML_PLAIN_SCALAR_STYLE)
            push_plain(d, s, n);
        else
            lua_pushlstring(L, s, n);
    } else if (!strcmp(tag, "!") || !strcmp(tag, TAG_PREFIX "str")) {
        lua_pushlstring(L, s, n);
    } else if (!strcmp(tag, TAG_PREFIX "null")) {
        if (!is_null(s, n))
            return fail(d, mark, "invalid !!null value '%s'", s);
        lua_pushvalue(L, d->null);
    } else if (!strcmp(tag, TAG_PREFIX "bool")) {
        int b = boolean(s, n);
        if (b < 0)
            return fail(d, mark, "invalid !!bool value '%s'", s);
        lua_pushboolean(L, b);
    } else if (!strcmp(tag, TAG_PREFIX "int")) {
        if (!push_int(L, s, n))
            return fail(d, mark, "invalid !!int value '%s'", s);
    } else if (!strcmp(tag, TAG_PREFIX "float")) {
        if (push_int(L, s, n)) {
            if (!lua_isnumber(L, -1)) { /* an int64: as a float */
                lua_pop(L, 1);
                lua_pushnumber(L, strtod(s, NULL));
            }
        } else if (!push_float(L, s, n)) {
            return fail(d, mark, "invalid !!float value '%s'", s);
        }
    } else if (!strcmp(tag, TAG_PREFIX "seq") || !strcmp(tag, TAG_PREFIX "map")) {
        return fail(d, mark, "!!%s on a scalar", tag + sizeof TAG_PREFIX - 1);
    } else {
        lua_pushlstring(L, s, n);
        if (!apply_handler(d, tag, mark))
            return 0;
    }
    const char *anchor = (const char *)e->data.scalar.anchor;
    if (anchor) {
        lua_pushvalue(L, -1);
        lua_setfield(L, d->anchors, anchor);
    }
    return 1;
}

static int value(Decoder *d);

/* The tag of a collection: none, its own type or another (handler). The
 * tag is copied to the stack (index returned, 0 for none) because the
 * event is freed by the next one. */
static int collection_tag(Decoder *d, const yaml_char_t *tag, const char *own) {
    if (!tag || !strcmp((const char *)tag, "!") || !strcmp((const char *)tag, own))
        return 0;
    lua_pushstring(d->L, (const char *)tag);
    return lua_gettop(d->L);
}

/* Ends a collection whose table is at the top: applies the handler of its
 * tag (stack index `tag`, 0 for none), points its anchor (the name at stack
 * index `anchor`, 0 for none) at the result, and removes both slots. */
static int finish_collection(Decoder *d, int tag, int anchor, yaml_mark_t mark) {
    lua_State *L = d->L;
    if (tag) {
        if (!apply_handler(d, lua_tostring(L, tag), mark))
            return 0;
        if (anchor) {
            lua_pushvalue(L, -1);
            lua_setfield(L, d->anchors, lua_tostring(L, anchor));
        }
    }
    /* The anchor's slot is above the tag's: remove it first. */
    if (anchor)
        lua_remove(L, anchor);
    if (tag)
        lua_remove(L, tag);
    return 1;
}

static int sequence(Decoder *d) {
    lua_State *L = d->L;
    yaml_event_t *e = &d->p->event;
    yaml_mark_t mark = e->start_mark;
    if (++d->depth > MAX_DEPTH)
        return fail(d, mark, "nesting deeper than %d levels", MAX_DEPTH);
    luaL_checkstack(L, 8, "yaml.decode");
    int tag = collection_tag(d, e->data.sequence_start.tag, TAG_PREFIX "seq");
    if (tag && !strcmp(lua_tostring(L, tag), TAG_PREFIX "map"))
        return fail(d, mark, "!!map on a sequence");
    int anchor = 0;
    if (e->data.sequence_start.anchor) {
        lua_pushstring(L, (const char *)e->data.sequence_start.anchor);
        anchor = lua_gettop(L);
    }
    lua_newtable(L);
    int list = lua_gettop(L);
    lua_pushvalue(L, d->array);
    lua_setmetatable(L, list);
    if (anchor) {
        lua_pushvalue(L, list);
        lua_setfield(L, d->anchors, lua_tostring(L, anchor));
    }
    int n = 0;
    for (;;) {
        if (!next(d))
            return 0;
        if (d->p->event.type == YAML_SEQUENCE_END_EVENT)
            break;
        if (!value(d))
            return 0;
        lua_rawseti(L, list, ++n);
    }
    --d->depth;
    return finish_collection(d, tag, anchor, mark);
}

/* Copies into the mapping at `map` the keys of each merged mapping (the
 * list at `merges`) that it does not have: its own keys win, then the
 * earlier merged mappings. */
static void apply_merges(lua_State *L, int map, int merges) {
    int count = (int)lua_objlen(L, merges);
    for (int i = 1; i <= count; ++i) {
        lua_rawgeti(L, merges, i);
        int source = lua_gettop(L);
        lua_pushnil(L);
        while (lua_next(L, source)) {
            lua_pushvalue(L, -2);
            lua_rawget(L, map);
            int missing = lua_isnil(L, -1);
            lua_pop(L, 1);
            if (missing) {
                lua_pushvalue(L, -2);
                lua_insert(L, -2);
                lua_rawset(L, map);
            } else {
                lua_pop(L, 1);
            }
        }
        lua_pop(L, 1);
    }
}

/* A mapping to merge: a mapping (not a sequence) table. */
static int is_mapping(Decoder *d, int index) {
    lua_State *L = d->L;
    if (!lua_istable(L, index))
        return 0;
    if (!lua_getmetatable(L, index))
        return 1;
    int sequence = lua_rawequal(L, -1, d->array);
    lua_pop(L, 1);
    return !sequence;
}

static int merge_value(Decoder *d, int merges, yaml_mark_t mark) {
    lua_State *L = d->L;
    int v = lua_gettop(L);
    if (is_mapping(d, v)) {
        lua_rawseti(L, merges, (int)lua_objlen(L, merges) + 1);
        return 1;
    }
    if (lua_istable(L, v)) {
        int count = (int)lua_objlen(L, v);
        for (int i = 1; i <= count; ++i) {
            lua_rawgeti(L, v, i);
            if (!is_mapping(d, -1))
                return fail(d, mark, "a merge (<<) takes a mapping or a list of mappings");
            lua_rawseti(L, merges, (int)lua_objlen(L, merges) + 1);
        }
        lua_pop(L, 1);
        return 1;
    }
    return fail(d, mark, "a merge (<<) takes a mapping or a list of mappings");
}

static int is_merge_key(const yaml_event_t *e) {
    if (e->type != YAML_SCALAR_EVENT || e->data.scalar.length != 2 || strcmp((const char *)e->data.scalar.value, "<<"))
        return 0;
    const char *tag = (const char *)e->data.scalar.tag;
    if (tag)
        return !strcmp(tag, TAG_PREFIX "merge");
    return e->data.scalar.style == YAML_PLAIN_SCALAR_STYLE;
}

static int mapping(Decoder *d) {
    lua_State *L = d->L;
    yaml_event_t *e = &d->p->event;
    yaml_mark_t mark = e->start_mark;
    if (++d->depth > MAX_DEPTH)
        return fail(d, mark, "nesting deeper than %d levels", MAX_DEPTH);
    luaL_checkstack(L, 10, "yaml.decode");
    int tag = collection_tag(d, e->data.mapping_start.tag, TAG_PREFIX "map");
    if (tag && !strcmp(lua_tostring(L, tag), TAG_PREFIX "seq"))
        return fail(d, mark, "!!seq on a mapping");
    int anchor = 0;
    if (e->data.mapping_start.anchor) {
        lua_pushstring(L, (const char *)e->data.mapping_start.anchor);
        anchor = lua_gettop(L);
    }
    lua_newtable(L); /* merges */
    int merges = lua_gettop(L);
    lua_newtable(L);
    int map = lua_gettop(L);
    if (anchor) {
        lua_pushvalue(L, map);
        lua_setfield(L, d->anchors, lua_tostring(L, anchor));
    }
    for (;;) {
        if (!next(d))
            return 0;
        e = &d->p->event;
        if (e->type == YAML_MAPPING_END_EVENT)
            break;
        yaml_mark_t key_mark = e->start_mark;
        if (is_merge_key(e)) {
            if (!next(d) || !value(d) || !merge_value(d, merges, key_mark))
                return 0;
            continue;
        }
        if (!value(d))
            return 0;
        int key = lua_gettop(L);
        if (lua_type(L, key) == LUA_TNUMBER && lua_tonumber(L, key) != lua_tonumber(L, key))
            return fail(d, key_mark, "NaN cannot be a key");
        lua_pushvalue(L, key);
        lua_rawget(L, map);
        if (!lua_isnil(L, -1)) {
            if (lua_type(L, key) == LUA_TSTRING)
                return fail(d, key_mark, "duplicate key '%s'", lua_tostring(L, key));
            return fail(d, key_mark, "duplicate key");
        }
        lua_pop(L, 1);
        if (!next(d) || !value(d))
            return 0;
        lua_rawset(L, map);
    }
    --d->depth;
    apply_merges(L, map, merges);
    lua_remove(L, merges);
    return finish_collection(d, tag, anchor, mark);
}

/* Pushes the value that starts at the current event. */
static int value(Decoder *d) {
    yaml_event_t *e = &d->p->event;
    switch (e->type) {
    case YAML_SCALAR_EVENT:
        return scalar(d);
    case YAML_SEQUENCE_START_EVENT:
        return sequence(d);
    case YAML_MAPPING_START_EVENT:
        return mapping(d);
    case YAML_ALIAS_EVENT: {
        const char *name = (const char *)e->data.alias.anchor;
        lua_getfield(d->L, d->anchors, name);
        if (lua_isnil(d->L, -1)) {
            lua_pop(d->L, 1);
            return fail(d, e->start_mark, "unknown alias *%s", name);
        }
        return 1;
    }
    default:
        return fail(d, e->start_mark, "unexpected event");
    }
}

/* decode(text, all, null, array_mt, handler) -> value | list of values,
 * or nil, message, "invalid". */
static int c_decode(lua_State *L) {
    size_t length;
    const char *text = luaL_checklstring(L, 1, &length);
    int all = lua_toboolean(L, 2);
    const char *func = all ? "yaml.decode_all" : "yaml.decode";
    luaL_checktype(L, 4, LUA_TTABLE);
    luaL_checktype(L, 5, LUA_TFUNCTION);
    lua_settop(L, 5);

    Parser *p = (Parser *)lua_newuserdata(L, sizeof *p);
    memset(p, 0, sizeof *p);
    if (luaL_newmetatable(L, "std.yaml.parser")) {
        lua_pushcfunction(L, parser_gc);
        lua_setfield(L, -2, "__gc");
    }
    lua_setmetatable(L, -2);
    if (!yaml_parser_initialize(&p->parser))
        return luaL_error(L, "%s: out of memory", func);
    p->ready = 1;
    yaml_parser_set_input_string(&p->parser, (const unsigned char *)text, length);

    Decoder d = {.L = L, .p = p, .null = 3, .array = 4, .handler = 5};
    lua_newtable(L); /* the documents */
    int documents = lua_gettop(L);
    lua_pushnil(L); /* the anchors of the current document */
    d.anchors = lua_gettop(L);
    int count = 0;
    if (!next(&d))
        goto invalid;
    for (;;) { /* STREAM-START, then documents */
        if (!next(&d))
            goto invalid;
        if (p->event.type == YAML_STREAM_END_EVENT)
            break;
        lua_newtable(L);
        lua_replace(L, d.anchors);
        if (!next(&d) || !value(&d))
            goto invalid;
        lua_rawseti(L, documents, ++count);
        if (!next(&d)) /* DOCUMENT-END */
            goto invalid;
        if (!all)
            break;
    }
    parser_free(p); /* now rather than at the next collection */
    if (all) {
        lua_pushvalue(L, documents);
    } else if (count == 0) {
        lua_pushvalue(L, d.null);
    } else {
        lua_rawgeti(L, documents, 1);
    }
    return 1;
invalid:
    return luna_std_fail(L, func, "invalid", "%s", d.message);
}

int luaopen_std_yaml_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"decode", c_decode},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
