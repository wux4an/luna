/*
 *  ________________________________________
 * / luna/src/std/xml/native.c              \
 * |                                        |
 * | @std.xml core: expat's events, batched |
 * | for Lua                                |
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
#include "lua.h"

#include "expat.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Separator of namespace URI and local name in expat's names: control
 * characters cannot appear in a URI or a name. */
#define NS_SEPARATOR '\x01'
#define META "std.xml.parser"

/* A parser: expat's, plus the events of the current feed (a Lua list:
 * kind, then its values) and the character data not yet flushed. */
typedef struct {
    XML_Parser parser;
    lua_State *L;
    int events; /* stack index of the event list during a feed */
    int count;
    char *text;
    size_t text_length, text_capacity;
    int namespaces;
    int done;          /* closed, or failed: no more input */
    char message[300]; /* the error, once failed */
} Parser;

static void add(Parser *p, const char *s) {
    lua_pushstring(p->L, s);
    lua_rawseti(p->L, p->events, ++p->count);
}

/* Pushes a name as luna shows it: "{uri}local" for a namespaced name
 * (with the namespaces option), else as written. */
static void push_name(Parser *p, const char *name) {
    const char *separator = p->namespaces ? strchr(name, NS_SEPARATOR) : NULL;
    if (!separator) {
        lua_pushstring(p->L, name);
        return;
    }
    lua_pushlstring(p->L, name, (size_t)(separator - name));
    lua_pushfstring(p->L, "{%s}%s", lua_tostring(p->L, -1), separator + 1);
    lua_remove(p->L, -2);
}

static void add_name(Parser *p, const char *name) {
    push_name(p, name);
    lua_rawseti(p->L, p->events, ++p->count);
}

static void flush_text(Parser *p) {
    if (p->text_length == 0)
        return;
    add(p, "text");
    lua_pushlstring(p->L, p->text, p->text_length);
    lua_rawseti(p->L, p->events, ++p->count);
    p->text_length = 0;
}

static void XMLCALL on_start(void *data, const XML_Char *name, const XML_Char **attrs) {
    Parser *p = (Parser *)data;
    flush_text(p);
    add(p, "start");
    add_name(p, name);
    lua_newtable(p->L);
    for (int i = 0; attrs[i]; i += 2) {
        push_name(p, attrs[i]);
        lua_pushstring(p->L, attrs[i + 1]);
        lua_rawset(p->L, -3);
    }
    lua_rawseti(p->L, p->events, ++p->count);
}

static void XMLCALL on_end(void *data, const XML_Char *name) {
    Parser *p = (Parser *)data;
    flush_text(p);
    add(p, "finish");
    add_name(p, name);
}

static void XMLCALL on_text(void *data, const XML_Char *s, int length) {
    Parser *p = (Parser *)data;
    size_t n = (size_t)length;
    if (p->text_length + n > p->text_capacity) {
        size_t capacity = p->text_capacity ? p->text_capacity : 256;
        while (capacity < p->text_length + n)
            capacity *= 2;
        char *grown = (char *)realloc(p->text, capacity);
        if (!grown) {
            XML_StopParser(p->parser, XML_FALSE);
            return;
        }
        p->text = grown, p->text_capacity = capacity;
    }
    memcpy(p->text + p->text_length, s, n);
    p->text_length += n;
}

static void XMLCALL on_comment(void *data, const XML_Char *s) {
    Parser *p = (Parser *)data;
    flush_text(p);
    add(p, "comment");
    add(p, s);
}

static void XMLCALL on_pi(void *data, const XML_Char *target, const XML_Char *value) {
    Parser *p = (Parser *)data;
    flush_text(p);
    add(p, "pi");
    add(p, target);
    add(p, value ? value : "");
}

static void XMLCALL on_doctype(void *data, const XML_Char *name, const XML_Char *system_id, const XML_Char *public_id,
                               int has_internal_subset) {
    (void)system_id, (void)public_id, (void)has_internal_subset;
    Parser *p = (Parser *)data;
    flush_text(p);
    add(p, "doctype");
    add(p, name);
}

static Parser *check_parser(lua_State *L) {
    return (Parser *)luaL_checkudata(L, 1, META);
}

static int parser_gc(lua_State *L) {
    Parser *p = (Parser *)lua_touserdata(L, 1);
    if (p->parser) {
        XML_ParserFree(p->parser);
        p->parser = NULL;
    }
    free(p->text);
    p->text = NULL;
    return 0;
}

/* new(namespaces) -> a parser. External entities are never loaded (no
 * handler is set and parameter entities are not parsed); expat's
 * protection against entity amplification stays on. */
static int c_new(lua_State *L) {
    int namespaces = lua_toboolean(L, 1);
    Parser *p = (Parser *)lua_newuserdata(L, sizeof *p);
    memset(p, 0, sizeof *p);
    luaL_getmetatable(L, META);
    lua_setmetatable(L, -2);
    p->namespaces = namespaces;
    p->parser = namespaces ? XML_ParserCreateNS(NULL, NS_SEPARATOR) : XML_ParserCreate(NULL);
    if (!p->parser)
        return luaL_error(L, "xml: out of memory");
    XML_SetUserData(p->parser, p);
    XML_SetElementHandler(p->parser, on_start, on_end);
    XML_SetCharacterDataHandler(p->parser, on_text);
    XML_SetCommentHandler(p->parser, on_comment);
    XML_SetProcessingInstructionHandler(p->parser, on_pi);
    XML_SetStartDoctypeDeclHandler(p->parser, on_doctype);
    XML_SetParamEntityParsing(p->parser, XML_PARAM_ENTITY_PARSING_NEVER);
    return 1;
}

/* parser:feed(chunk, final) -> events, nil | events, message. The events
 * found before an error are returned too. After the last chunk or an
 * error, the parser takes no more input. */
static int c_feed(lua_State *L) {
    Parser *p = check_parser(L);
    size_t length;
    const char *chunk = luaL_checklstring(L, 2, &length);
    int final = lua_toboolean(L, 3);
    lua_settop(L, 3);
    lua_newtable(L);
    if (p->done) {
        lua_pushstring(L, p->message[0] ? p->message : "the parser is closed");
        return 2;
    }
    p->L = L;
    p->events = lua_gettop(L);
    p->count = 0;
    enum XML_Status status = XML_Parse(p->parser, chunk, (int)length, final);
    if (status == XML_STATUS_OK && final)
        flush_text(p);
    p->L = NULL;
    if (status != XML_STATUS_OK) {
        enum XML_Error code = XML_GetErrorCode(p->parser);
        const char *what = code == XML_ERROR_ABORTED ? "out of memory" : XML_ErrorString(code);
        snprintf(p->message, sizeof p->message, "line %lu, column %lu: %s",
                 (unsigned long)XML_GetCurrentLineNumber(p->parser),
                 (unsigned long)XML_GetCurrentColumnNumber(p->parser) + 1, what);
        p->done = 1;
        lua_pushstring(L, p->message);
        return 2;
    }
    if (final)
        p->done = 1;
    lua_pushnil(L);
    return 2;
}

int luaopen_std_xml_native(lua_State *L) {
    static const luaL_Reg methods[] = {
        {"feed", c_feed},
        {NULL, NULL},
    };
    static const luaL_Reg functions[] = {
        {"new", c_new},
        {NULL, NULL},
    };
    luaL_newmetatable(L, META);
    lua_pushcfunction(L, parser_gc);
    lua_setfield(L, -2, "__gc");
    lua_newtable(L);
    luaL_register(L, NULL, methods);
    lua_setfield(L, -2, "__index");
    lua_pop(L, 1);
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    return 1;
}
