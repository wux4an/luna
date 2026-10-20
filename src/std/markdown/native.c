/*
 *  ______________________________________
 * / luna/src/std/markdown/native.c       \
 * |                                      |
 * | @std.markdown core: md4c's callbacks |
 * | into a syntax tree                   |
 * |                                      |
 * | License: MPL 2.0                     |
 * |                                      |
 * \ Copyright (c) 2026 wux4an            /
 *  --------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "lauxlib.h"
#include "lua.h"

#include "entity.h"
#include "md4c.h"

#include <stdlib.h>
#include <string.h>

/* The open node is at `base`, the top of the Lua stack; its ancestors,
 * from the document down, are in the table at `ancestors` (`depth` of
 * them): the stack stays the same size however deep the document nests.
 * Text is gathered in `buffer` and becomes a node (or a leaf's `text`)
 * when something else happens. */
typedef struct {
    lua_State *L;
    int base;
    int ancestors;
    int depth;
    int leaf;    /* inside a code span, code block or HTML block */
    int pending; /* what the buffer holds: 0 nothing, 1 text, 2 inline HTML */
    char *buffer;
    size_t length, capacity;
    int failed;
} Builder;

static int append(Builder *b, const char *s, size_t n) {
    if (b->length + n > b->capacity) {
        size_t capacity = b->capacity ? b->capacity : 256;
        while (capacity < b->length + n)
            capacity *= 2;
        char *grown = (char *)realloc(b->buffer, capacity);
        if (!grown) {
            b->failed = 1;
            return 0;
        }
        b->buffer = grown, b->capacity = capacity;
    }
    memcpy(b->buffer + b->length, s, n);
    b->length += n;
    return 1;
}

static void append_codepoint(Builder *b, unsigned c) {
    char utf8[4];
    size_t n;
    if (c == 0 || c > 0x10FFFF || (c >= 0xD800 && c <= 0xDFFF))
        c = 0xFFFD;
    if (c <= 0x7F) {
        utf8[0] = (char)c, n = 1;
    } else if (c <= 0x7FF) {
        utf8[0] = (char)(0xC0 | c >> 6), utf8[1] = (char)(0x80 | (c & 0x3F)), n = 2;
    } else if (c <= 0xFFFF) {
        utf8[0] = (char)(0xE0 | c >> 12), utf8[1] = (char)(0x80 | (c >> 6 & 0x3F));
        utf8[2] = (char)(0x80 | (c & 0x3F)), n = 3;
    } else {
        utf8[0] = (char)(0xF0 | c >> 18), utf8[1] = (char)(0x80 | (c >> 12 & 0x3F));
        utf8[2] = (char)(0x80 | (c >> 6 & 0x3F)), utf8[3] = (char)(0x80 | (c & 0x3F)), n = 4;
    }
    append(b, utf8, n);
}

static unsigned hex_value(char c) {
    return c <= '9' ? (unsigned)(c - '0') : (unsigned)((c | 0x20) - 'a' + 10);
}

/* A character reference as UTF-8 (md4c passes only well-formed ones; an
 * unknown name stays as written). */
static void append_entity(Builder *b, const char *s, size_t n) {
    if (n > 3 && s[1] == '#') {
        unsigned c = 0;
        int hex = s[2] == 'x' || s[2] == 'X';
        for (size_t i = hex ? 3 : 2; i < n - 1; ++i) {
            c = hex ? c * 16 + hex_value(s[i]) : c * 10 + (unsigned)(s[i] - '0');
            if (c > 0x10FFFF)
                c = 0x110000; /* stays invalid without overflowing */
        }
        append_codepoint(b, c);
        return;
    }
    const ENTITY *entity = entity_lookup(s, (MD_SIZE)n);
    if (!entity) {
        append(b, s, n);
        return;
    }
    append_codepoint(b, entity->codepoints[0]);
    if (entity->codepoints[1])
        append_codepoint(b, entity->codepoints[1]);
}

/* Adds the node at the top of the stack to the open node below it. */
static void add_child(Builder *b) {
    lua_State *L = b->L;
    lua_rawseti(L, -2, (int)lua_objlen(L, -2) + 1);
}

static void flush(Builder *b) {
    if (b->leaf || !b->pending)
        return;
    lua_State *L = b->L;
    lua_createtable(L, 0, 2);
    lua_pushstring(L, b->pending == 2 ? "html" : "text");
    lua_setfield(L, -2, "type");
    lua_pushlstring(L, b->buffer, b->length);
    lua_setfield(L, -2, "text");
    add_child(b);
    b->pending = 0;
    b->length = 0;
}

static void open_node(Builder *b, const char *type) {
    flush(b);
    lua_State *L = b->L;
    lua_rawseti(L, b->ancestors, ++b->depth); /* the open node becomes an ancestor */
    lua_newtable(L);
    lua_pushstring(L, type);
    lua_setfield(L, -2, "type");
}

/* The open node goes to its parent, which is open again. */
static void close_node(Builder *b) {
    flush(b);
    if (b->depth == 0)
        return;
    lua_State *L = b->L;
    lua_rawgeti(L, b->ancestors, b->depth);
    lua_pushnil(L);
    lua_rawseti(L, b->ancestors, b->depth--);
    lua_insert(L, -2);
    add_child(b);
}

static void set_string(Builder *b, const char *field, const char *value) {
    lua_pushstring(b->L, value);
    lua_setfield(b->L, -2, field);
}

static void set_integer(Builder *b, const char *field, lua_Integer value) {
    lua_pushinteger(b->L, value);
    lua_setfield(b->L, -2, field);
}

static void set_boolean(Builder *b, const char *field, int value) {
    lua_pushboolean(b->L, value);
    lua_setfield(b->L, -2, field);
}

/* An attribute (href, title, info…) with its references resolved; absent
 * attributes (NULL text) are left unset. */
static void set_attribute(Builder *b, const char *field, const MD_ATTRIBUTE *attr) {
    if (!attr->text)
        return;
    size_t saved = b->length;
    for (int i = 0; attr->substr_offsets[i] < attr->size; ++i) {
        const char *s = attr->text + attr->substr_offsets[i];
        size_t n = attr->substr_offsets[i + 1] - attr->substr_offsets[i];
        switch (attr->substr_types[i]) {
        case MD_TEXT_NULLCHAR:
            append_codepoint(b, 0);
            break;
        case MD_TEXT_ENTITY:
            append_entity(b, s, n);
            break;
        default:
            append(b, s, n);
        }
    }
    lua_pushlstring(b->L, b->buffer + saved, b->length - saved);
    lua_setfield(b->L, -2, field);
    b->length = saved;
}

static const char *ALIGN[] = {"default", "left", "center", "right"};

static int enter_block(MD_BLOCKTYPE type, void *detail, void *data) {
    Builder *b = (Builder *)data;
    switch (type) {
    case MD_BLOCK_DOC:
        return 0; /* the document is already on the stack */
    case MD_BLOCK_QUOTE:
        open_node(b, "blockquote");
        break;
    case MD_BLOCK_UL: {
        const MD_BLOCK_UL_DETAIL *d = (const MD_BLOCK_UL_DETAIL *)detail;
        open_node(b, "list");
        set_boolean(b, "ordered", 0);
        set_boolean(b, "tight", d->is_tight);
        set_string(b, "bullet", (char[]){d->mark, 0});
        break;
    }
    case MD_BLOCK_OL: {
        const MD_BLOCK_OL_DETAIL *d = (const MD_BLOCK_OL_DETAIL *)detail;
        open_node(b, "list");
        set_boolean(b, "ordered", 1);
        set_boolean(b, "tight", d->is_tight);
        set_integer(b, "start", (lua_Integer)d->start);
        set_string(b, "delimiter", (char[]){d->mark_delimiter, 0});
        break;
    }
    case MD_BLOCK_LI: {
        const MD_BLOCK_LI_DETAIL *d = (const MD_BLOCK_LI_DETAIL *)detail;
        open_node(b, "item");
        if (d->is_task) {
            set_boolean(b, "task", 1);
            set_boolean(b, "checked", d->task_mark == 'x' || d->task_mark == 'X');
        }
        break;
    }
    case MD_BLOCK_HR:
        open_node(b, "thematic_break");
        break;
    case MD_BLOCK_H:
        open_node(b, "heading");
        set_integer(b, "level", ((const MD_BLOCK_H_DETAIL *)detail)->level);
        break;
    case MD_BLOCK_CODE: {
        const MD_BLOCK_CODE_DETAIL *d = (const MD_BLOCK_CODE_DETAIL *)detail;
        open_node(b, "code_block");
        set_boolean(b, "fenced", d->fence_char != 0);
        set_attribute(b, "info", &d->info);
        set_attribute(b, "lang", &d->lang);
        b->leaf = 1;
        break;
    }
    case MD_BLOCK_HTML:
        open_node(b, "html_block");
        b->leaf = 1;
        break;
    case MD_BLOCK_P:
        open_node(b, "paragraph");
        break;
    case MD_BLOCK_TABLE:
        open_node(b, "table");
        set_integer(b, "columns", ((const MD_BLOCK_TABLE_DETAIL *)detail)->col_count);
        break;
    case MD_BLOCK_THEAD:
        open_node(b, "table_head");
        break;
    case MD_BLOCK_TBODY:
        open_node(b, "table_body");
        break;
    case MD_BLOCK_TR:
        open_node(b, "table_row");
        break;
    case MD_BLOCK_TH:
    case MD_BLOCK_TD:
        open_node(b, "table_cell");
        set_boolean(b, "header", type == MD_BLOCK_TH);
        set_string(b, "align", ALIGN[((const MD_BLOCK_TD_DETAIL *)detail)->align]);
        break;
    default:
        open_node(b, "unknown"); /* extensions luna does not enable */
        break;
    }
    return 0;
}

/* Ends a leaf: its gathered text becomes its `text`. */
static void close_leaf(Builder *b) {
    lua_pushlstring(b->L, b->buffer, b->length);
    lua_setfield(b->L, -2, "text");
    b->length = 0;
    b->leaf = 0;
}

static int leave_block(MD_BLOCKTYPE type, void *detail, void *data) {
    (void)detail;
    Builder *b = (Builder *)data;
    if (type == MD_BLOCK_DOC) {
        flush(b);
        return 0;
    }
    if (type == MD_BLOCK_CODE || type == MD_BLOCK_HTML)
        close_leaf(b);
    close_node(b);
    return 0;
}

static int enter_span(MD_SPANTYPE type, void *detail, void *data) {
    Builder *b = (Builder *)data;
    switch (type) {
    case MD_SPAN_EM:
        open_node(b, "emphasis");
        break;
    case MD_SPAN_STRONG:
        open_node(b, "strong");
        break;
    case MD_SPAN_DEL:
        open_node(b, "strikethrough");
        break;
    case MD_SPAN_A: {
        const MD_SPAN_A_DETAIL *d = (const MD_SPAN_A_DETAIL *)detail;
        open_node(b, "link");
        set_attribute(b, "href", &d->href);
        set_attribute(b, "title", &d->title);
        if (d->is_autolink)
            set_boolean(b, "autolink", 1);
        break;
    }
    case MD_SPAN_IMG: {
        const MD_SPAN_IMG_DETAIL *d = (const MD_SPAN_IMG_DETAIL *)detail;
        open_node(b, "image");
        set_attribute(b, "src", &d->src);
        set_attribute(b, "title", &d->title);
        break;
    }
    case MD_SPAN_CODE:
        open_node(b, "code");
        b->leaf = 1;
        break;
    default:
        open_node(b, "unknown");
        break;
    }
    return 0;
}

static int leave_span(MD_SPANTYPE type, void *detail, void *data) {
    (void)detail;
    Builder *b = (Builder *)data;
    if (type == MD_SPAN_CODE)
        close_leaf(b);
    close_node(b);
    return 0;
}

static void add_break(Builder *b, const char *type) {
    flush(b);
    lua_createtable(b->L, 0, 1);
    lua_pushstring(b->L, type);
    lua_setfield(b->L, -2, "type");
    add_child(b);
}

static int text(MD_TEXTTYPE type, const MD_CHAR *s, MD_SIZE size, void *data) {
    Builder *b = (Builder *)data;
    if (b->leaf) { /* code and HTML blocks, code spans: text as it is */
        if (type == MD_TEXT_NULLCHAR)
            append_codepoint(b, 0);
        else if (type == MD_TEXT_ENTITY)
            append_entity(b, s, size);
        else
            append(b, s, size);
        return b->failed;
    }
    switch (type) {
    case MD_TEXT_BR:
        add_break(b, "hardbreak");
        break;
    case MD_TEXT_SOFTBR:
        add_break(b, "softbreak");
        break;
    case MD_TEXT_HTML:
        if (b->pending == 1)
            flush(b);
        b->pending = 2;
        append(b, s, size);
        break;
    default:
        if (b->pending == 2)
            flush(b);
        b->pending = 1;
        if (type == MD_TEXT_NULLCHAR)
            append_codepoint(b, 0);
        else if (type == MD_TEXT_ENTITY)
            append_entity(b, s, size);
        else
            append(b, s, size);
    }
    return b->failed;
}

/* The buffer is in a userdata, so an error while building frees it. */
static int buffer_gc(lua_State *L) {
    Builder *b = (Builder *)lua_touserdata(L, 1);
    free(b->buffer);
    b->buffer = NULL;
    return 0;
}

/* parse(text, flags) -> the document node. */
static int c_parse(lua_State *L) {
    size_t length;
    const char *source = luaL_checklstring(L, 1, &length);
    unsigned flags = (unsigned)luaL_checkinteger(L, 2);
    lua_settop(L, 2);
    Builder *b = (Builder *)lua_newuserdata(L, sizeof *b);
    memset(b, 0, sizeof *b);
    lua_newtable(L);
    lua_pushcfunction(L, buffer_gc);
    lua_setfield(L, -2, "__gc");
    lua_setmetatable(L, -2);
    b->L = L;
    lua_newtable(L);
    b->ancestors = lua_gettop(L);
    lua_newtable(L); /* the document */
    lua_pushliteral(L, "document");
    lua_setfield(L, -2, "type");
    b->base = lua_gettop(L);
    MD_PARSER parser = {0, flags, enter_block, leave_block, enter_span, leave_span, text, NULL, NULL};
    int status = md_parse(source, (MD_SIZE)length, &parser, b);
    if (status != 0 || b->failed)
        return luaL_error(L, "markdown: out of memory");
    lua_settop(L, b->base);
    return 1;
}

int luaopen_std_markdown_native(lua_State *L) {
    static const luaL_Reg functions[] = {
        {"parse", c_parse},
        {NULL, NULL},
    };
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    lua_pushinteger(L, MD_FLAG_TABLES | MD_FLAG_STRIKETHROUGH | MD_FLAG_TASKLISTS | MD_FLAG_PERMISSIVEAUTOLINKS);
    lua_setfield(L, -2, "GFM");
    lua_pushinteger(L, MD_FLAG_NOHTML);
    lua_setfield(L, -2, "NOHTML");
    lua_pushinteger(L, MD_FLAG_HARD_SOFT_BREAKS);
    lua_setfield(L, -2, "HARD_BREAKS");
    return 1;
}
